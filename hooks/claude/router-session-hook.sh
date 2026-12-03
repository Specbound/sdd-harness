#!/bin/bash
# purpose: Starts the model router at session start and stops it at session end.
# router-session-hook.sh — SessionStart/SessionEnd hook that keeps the model
# router (sentinel + worker + jeff) running only while a harness-active
# session needs it. Registered for both events; the event name in the hook
# input picks `up` or `down`.
#
# A project is routed only when router-setup.sh wired its
# .claude/settings.local.json (env.ANTHROPIC_BASE_URL -> sentinel). An
# unwired project is a no-op here, so nothing starts for it.
#
# SessionStart failure is loud: a wired session whose sentinel is not
# listening cannot reach the API at all.

HOOK_INPUT="$(cat 2>/dev/null || true)"
EVENT="$(printf '%s' "$HOOK_INPUT" | jq -r '.hook_event_name // empty' 2>/dev/null || true)"
SESSION_ID="$(printf '%s' "$HOOK_INPUT" | jq -r '.session_id // empty' 2>/dev/null || true)"
[ -n "$SESSION_ID" ] || exit 0

SDD_ROOT="$(cat "$HOME/.sdd-harness-root" 2>/dev/null || true)"
CTL="$SDD_ROOT/scripts/router/router-ctl.sh"
[ -n "$SDD_ROOT" ] && [ -f "$CTL" ] || exit 0

PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$PWD}"

case "$EVENT" in
  SessionStart)
    bash "$CTL" wired "$PROJECT_DIR" || exit 0
    if ! out="$(bash "$CTL" up "$SESSION_ID" 2>&1)"; then
      # Fail open: a project left pointing at a sentinel that is not listening
      # gets ConnectionRefused on every API call — the Claude Code extension
      # just spins. Remove the routing from this project's settings.local.json
      # (the only file router-setup.sh wired) so Claude Code talks to the API
      # directly; router-setup.sh re-wires it once the cause is fixed.
      LOCAL_JSON="$PROJECT_DIR/.claude/settings.local.json"
      TMP_JSON="$LOCAL_JSON.router-unwire.$$"
      if jq 'del(.env.ANTHROPIC_BASE_URL) | if .env == {} then del(.env) else . end' "$LOCAL_JSON" > "$TMP_JSON" 2>/dev/null \
         && mv "$TMP_JSON" "$LOCAL_JSON"; then
        UNWIRED="Unwired ANTHROPIC_BASE_URL from $LOCAL_JSON so Claude Code uses the API directly (restart the session if requests still fail)."
      else
        rm -f "$TMP_JSON"
        UNWIRED="Could not unwire $LOCAL_JSON — remove env.ANTHROPIC_BASE_URL from it by hand."
      fi
      echo "[ROUTER-DOWN] $out"
      echo "The model router failed to start. $UNWIRED Tell the user; re-enable routing after fixing the cause with: bash $SDD_ROOT/scripts/setup/router-setup.sh"
    fi
    ;;
  SessionEnd)
    bash "$CTL" down "$SESSION_ID" >/dev/null 2>&1 || true
    ;;
esac
exit 0
