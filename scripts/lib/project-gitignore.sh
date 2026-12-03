# shellcheck shell=bash
# =============================================================================
# project-gitignore.sh — keep harness-generated files out of a project's repo.
# =============================================================================
# Everything the harness writes into a project is regenerable output, not
# source: .claude/ and specs/ are rebuilt by install.sh / update.sh, CLAUDE.md
# is templated per project, AGENTS.md is written by `lean-ctx setup`, ERRORS.md
# is a per-machine failure log, and the editor/agent tool dirs are local state.
# None of it belongs in the project's history.
#
# Two halves, both enforced:
#   1. every entry below is an active line in the project's .gitignore;
#   2. any of those paths git already tracks is untracked (`git rm --cached`),
#      because an ignore rule never untracks a file git already has. The files
#      stay on disk; the project's next commit records their removal.
#
# The one opt-out is a committed `.sdd-keep-tracked` at the project root: a
# team repo whose CLAUDE.md, AGENTS.md or .claude/settings.json are shared with
# people who do not run the harness. Format — one repo-relative path per line,
# `#` starts a comment, a trailing `/` keeps everything under that directory:
#
#   CLAUDE.md
#   .claude/settings.json
#   .claude/skills/test-local/
#
# A kept path is never untracked, and a kept entry gets no .gitignore line.
# The file is committed so the choice survives a fresh clone on a new machine;
# a local-only opt-out would be undone by the next install there. Other harness
# writers honour it too: hooks go to settings.local.json when
# .claude/settings.json is kept (sync-hook-registrations.py,
# wrap-hook-commands.py), and the GitNexus block goes to CLAUDE.local.md when
# CLAUDE.md / AGENTS.md is kept (gitnexus-reconcile.sh).
#
# A commented-out .gitignore entry (`# .claude/`) is still not an opt-out.
#
# Both install.sh (first-time) and update.sh (every sync) call this, so a
# project installed before an entry was added picks it up on the next update.
#
# Usage:
#   . "$__here/scripts/lib/project-gitignore.sh"
#   ensure_gitignore "$PROJECT_DIR"
#   sdd_is_kept "$PROJECT_DIR" CLAUDE.md && ...
# =============================================================================

# The full local-only set. Add here and every installed project inherits it.
SDD_GITIGNORE_ENTRIES=(".claude/" "specs/" "CLAUDE.md" "CLAUDE.local.md" "AGENTS.md" "ERRORS.md"
                       ".cursor/" ".serena/" ".gitnexus/" ".worktrees/" ".mcp.json")

SDD_KEEP_TRACKED_FILE=".sdd-keep-tracked"

# Print <project_dir>'s kept paths, one per line, comments and blanks dropped.
sdd_keep_tracked_paths() {
  local f="$1/$SDD_KEEP_TRACKED_FILE"
  [ -f "$f" ] || return 0
  sed -e 's/#.*//' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' "$f" | grep -v '^$' || true
}

# 0 when <rel_path> is kept: listed exactly, or under a listed `dir/`.
sdd_is_kept() {
  local project_dir="$1" path="$2" k
  while IFS= read -r k; do
    [ -n "$k" ] || continue
    case "$k" in
      */) case "$path" in "$k"*) return 0 ;; esac ;;
      *)  [ "$path" = "$k" ] && return 0 ;;
    esac
  done <<EOF
$(sdd_keep_tracked_paths "$project_dir")
EOF
  return 1
}

# Append any missing entries to <project_dir>/.gitignore, idempotently, then
# untrack any harness path the project's index still holds.
# A commented-out entry (`# .claude/`) does not count as present, and the
# active line is appended after it. An entry that is itself kept is skipped.
# Always returns 0 — callers run under `set -e`, and "nothing to add" is the
# normal case on every re-run, not a failure.
ensure_gitignore() {
  local project_dir="$1"
  local gitignore="$project_dir/.gitignore"
  local entry added=false new=""
  touch "$gitignore"
  for entry in "${SDD_GITIGNORE_ENTRIES[@]}"; do
    sdd_is_kept "$project_dir" "$entry" && continue
    # Match the exact line to avoid false positives (e.g. ".claude/" vs ".claudeignore").
    if ! grep -qxF "$entry" "$gitignore" 2>/dev/null; then
      if [ "$added" = false ]; then
        # Separate from prior content with a blank line + header, once.
        [ -s "$gitignore" ] && printf '\n' >> "$gitignore"
        echo "# SDD harness — local-only, never committed" >> "$gitignore"
        added=true
      fi
      echo "$entry" >> "$gitignore"; new="$new $entry"
    fi
  done
  if [ "$added" = true ]; then
    echo "  Added harness entries to .gitignore:$new"
  fi
  untrack_harness_paths "$project_dir"
  return 0
}

# Remove every harness path from <project_dir>'s git index, keeping the files
# on disk and skipping kept paths. No-op outside a git work tree or when
# nothing harness is tracked.
untrack_harness_paths() {
  local project_dir="$1"
  local entry path total=0
  local drop=()
  git -C "$project_dir" rev-parse --is-inside-work-tree > /dev/null 2>&1 || return 0
  for entry in "${SDD_GITIGNORE_ENTRIES[@]}"; do
    drop=()
    while IFS= read -r path; do
      [ -n "$path" ] || continue
      sdd_is_kept "$project_dir" "$path" || drop+=("$path")
    done <<EOF
$(git -C "$project_dir" ls-files -- "$entry" 2>/dev/null)
EOF
    [ "${#drop[@]}" -gt 0 ] || continue
    if git -C "$project_dir" rm --cached --quiet -- "${drop[@]}" > /dev/null 2>&1; then
      total=$((total + ${#drop[@]}))
    else
      echo "  WARNING: could not untrack $entry in $project_dir" >&2
    fi
  done
  if [ "$total" -gt 0 ]; then
    echo "  Untracked $total harness file(s) (kept on disk) — commit to record the removal."
  fi
  return 0
}
