#!/usr/bin/env bash
# router-failopen.test.sh — the model router must never leave a Claude Code
# session pointed at something that cannot answer. Covers the three ways a new
# machine used to get stuck:
#
#   A. router-setup.sh run from inside a routed Claude Code session inherits
#      ANTHROPIC_BASE_URL = the sentinel's own address. It used to abort with
#      "already equals this router's own address"; now it skips that value and
#      records the SDK default.
#   B. A self-loop already stored in router.toml is re-discovered, not kept.
#   C. A foreign process holding the sentinel port is detected (router-ctl up
#      fails instead of adopting it), the foreign process is left alone, and
#      router-session-hook.sh unwires the project so Claude Code goes direct.
#
# Hermetic: throwaway $HOME, a free high port for the sentinel, uv's real
# interpreter/cache dirs (so nothing is downloaded). Run directly:
#   scripts/router/router-failopen.test.sh

set -u

HERE="$(cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
HARNESS="$(cd -P -- "$HERE/../.." && pwd -P)"

command -v uv >/dev/null 2>&1 || { echo "SKIP: uv not on PATH"; exit 0; }
command -v jq >/dev/null 2>&1 || { echo "SKIP: jq not on PATH"; exit 0; }
command -v lsof >/dev/null 2>&1 || { echo "SKIP: lsof not on PATH"; exit 0; }
export UV_PYTHON_INSTALL_DIR="$(uv python dir)"
export UV_CACHE_DIR="$(uv cache dir)"

PASS=0
FAIL=0
check() { # check <label> <want> <got>
  if [ "$2" = "$3" ]; then PASS=$((PASS+1)); echo "PASS: $1"; else FAIL=$((FAIL+1)); echo "FAIL: $1 (want=$2 got=$3)"; fi
}
check_contains() { # check_contains <label> <haystack> <needle>
  case "$2" in *"$3"*) PASS=$((PASS+1)); echo "PASS: $1" ;; *) FAIL=$((FAIL+1)); echo "FAIL: $1 (missing: $3)"; esac
}

TMP="$(mktemp -d)"
FOREIGN_PID=""
cleanup() {
  [ -n "$FOREIGN_PID" ] && kill "$FOREIGN_PID" 2>/dev/null
  rm -rf "$TMP"
}
trap cleanup EXIT

free_port() {
  local p
  for p in $(seq 18700 18790); do
    (exec 3<>"/dev/tcp/127.0.0.1/$p") 2>/dev/null || { echo "$p"; return 0; }
  done
  return 1
}
PORT="$(free_port)" || { echo "SKIP: no free port"; exit 0; }
OWN="http://127.0.0.1:$PORT"

new_home() { # new_home <name> <upstream-value> — router.toml on $PORT
  local h="$TMP/$1"
  mkdir -p "$h/.sdd-router" "$h/.claude"
  sed -e "s|^port = .*|port = $PORT|" -e "s|^upstream = .*|upstream = \"$2\"|" \
    "$HARNESS/templates/router.toml.template" > "$h/.sdd-router/router.toml"
  : > "$h/projects.txt"
  echo "$h"
}

upstream_of() { grep '^upstream = ' "$1/.sdd-router/router.toml"; }

# ── A: inherited self-address is skipped, not fatal ───────────────────────
H="$(new_home a "")"
out="$(HOME="$H" SDD_PROJECTS_TXT="$H/projects.txt" ANTHROPIC_BASE_URL="$OWN" \
  "$HARNESS/scripts/setup/router-setup.sh" 2>&1)"; rc=$?
check "A: setup succeeds with ANTHROPIC_BASE_URL = own address" "0" "$rc"
check_contains "A: own address reported as ignored" "$out" "Ignoring ANTHROPIC_BASE_URL=$OWN"
check "A: SDK default recorded as upstream" 'upstream = "https://api.anthropic.com"' "$(upstream_of "$H")"

# ── B: stored self-loop is re-discovered ──────────────────────────────────
H="$(new_home b "$OWN")"
out="$(HOME="$H" SDD_PROJECTS_TXT="$H/projects.txt" ANTHROPIC_BASE_URL="" \
  "$HARNESS/scripts/setup/router-setup.sh" 2>&1)"; rc=$?
check "B: setup succeeds with a stored self-loop" "0" "$rc"
check_contains "B: self-loop reported" "$out" "self-loop"
check "B: self-loop replaced by SDK default" 'upstream = "https://api.anthropic.com"' "$(upstream_of "$H")"

# ── C: foreign listener on the sentinel port ──────────────────────────────
H="$(new_home c "https://api.anthropic.com")"
python3 -m http.server "$PORT" --bind 127.0.0.1 >/dev/null 2>&1 &
FOREIGN_PID=$!
for _ in $(seq 1 50); do (exec 3<>"/dev/tcp/127.0.0.1/$PORT") 2>/dev/null && break; sleep 0.1; done

out="$(HOME="$H" "$HARNESS/scripts/router/router-ctl.sh" up test-session-c 2>&1)"; rc=$?
check "C1: router-ctl up refuses a foreign sentinel port" "1" "$rc"
check_contains "C1: names the foreign owner" "$out" "non-harness process — pid $FOREIGN_PID"
kill -0 "$FOREIGN_PID" 2>/dev/null; check "C1: foreign process left running" "0" "$?"

PROJECT="$TMP/project-c"
mkdir -p "$PROJECT/.claude"
printf '{"env":{"ANTHROPIC_BASE_URL":"%s","KEEP":"1"},"other":true}\n' "$OWN" > "$PROJECT/.claude/settings.local.json"
echo "$HARNESS" > "$H/.sdd-harness-root"
out="$(printf '{"hook_event_name":"SessionStart","session_id":"test-session-c2"}' \
  | HOME="$H" CLAUDE_PROJECT_DIR="$PROJECT" "$HARNESS/hooks/claude/router-session-hook.sh" 2>&1)"; rc=$?
check "C2: hook exits 0 (never blocks the session)" "0" "$rc"
check_contains "C2: hook reports ROUTER-DOWN" "$out" "[ROUTER-DOWN]"
check "C2: project unwired" "" "$(jq -r '.env.ANTHROPIC_BASE_URL // empty' "$PROJECT/.claude/settings.local.json")"
check "C2: other env keys kept" "1" "$(jq -r '.env.KEEP' "$PROJECT/.claude/settings.local.json")"
check "C2: other top-level keys kept" "true" "$(jq -r '.other' "$PROJECT/.claude/settings.local.json")"

HOME="$H" "$HARNESS/scripts/router/router-ctl.sh" stop >/dev/null 2>&1

echo ""
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
