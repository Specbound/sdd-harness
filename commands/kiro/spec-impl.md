---
description: Execute spec tasks using TDD methodology
allowed-tools: Read, Task, Skill, Write, Edit, Grep, Glob, Bash
argument-hint: <feature-name> [task-numbers]
---

# Implementation Task Executor

## Parse Arguments
- Feature name: `$1`
- Task numbers: `$2` (optional)
  - Format: "1.1" (single task) or "1,2,3" (multiple tasks)
  - If not provided: Execute all pending tasks

## Validate
Check that tasks have been generated:
- Verify `specs/$1/` exists
- Verify `specs/$1/tasks.md` exists

If validation fails, inform user to complete tasks generation first.

## Task Selection Logic

**Parse task numbers from `$2`** (perform this in Slash Command before invoking Subagent):
- If `$2` provided: Parse task numbers (e.g., "1.1", "1,2,3")
- Otherwise: Read `specs/$1/tasks.md` and find all unchecked tasks (`- [ ]`)

## Phase -1: Pre-Implementation Gates

Before delegating to the TDD agent, run this checklist against `specs/$1/tasks.md` and `specs/$1/design.md`. Surface any failure to the user and wait for confirmation before proceeding.

**Simplicity Gate**
- [ ] Implementation has ≤3 main components for this feature?
- [ ] No tasks contain "future-proof", "extensible", "generic", or "might need" language?

**Anti-Abstraction Gate**
- [ ] Tasks use framework features directly — no wrapper layers proposed without explicit rationale?
- [ ] Single data model representation (no parallel DTO/entity/domain object duplication)?

**Integration-First Gate**
- [ ] API contracts or interface definitions exist in design.md before any implementation task?
- [ ] At least one integration/contract test task appears before any unit-only implementation task?

**Decision-Budget Gate**
- [ ] Does every task leave the implementer *inheriting* decisions rather than making them?
- [ ] Is every deliberately-open freedom named in the task as delegated ("implementer's choice: X")?

The three gates above check for over-engineering and integration ordering — all
failures of *too much*. This one checks the opposite: under-specification. An
unnamed freedom is a spec gap, and it does not fail loudly. It produces working,
tested code that quietly embeds an architecture the user never chose, and it
surfaces later as a fat entry in the choices ledger. Naming the freedom is what
turns it from a silent decision into a delegated one.

If all gates pass: proceed to subagent invocation.
If any gate fails: show the failing item(s), ask the user to confirm or fix before continuing. This is a soft gate — user can override with "proceed anyway".

## Task Loop (one subagent per sub-task, independent sub-tasks in parallel)

**Terms.** A *task* is a top-level number (`1`, `2`). A *sub-task* is `N.M`
(`1.1`, `1.2`). A task with no `N.M` children is its own single sub-task.

Resolve the target list (from `$2`, or all unchecked sub-tasks). A bare task
number in `$2` (e.g. `2`) expands to all its unchecked sub-tasks. Group the
targets by parent task, in tasks.md order.

For each task group:
1. Plan the group into **waves** (see Wave Planning). Run each wave's
   Step 1 calls, then wait for the whole wave before starting the next.
   Never batch sub-tasks into one `spec-tdd-impl-agent` call — each gets a
   fresh subagent so context never bloats. Do **not** review, audit, or stop
   for the user between sub-tasks or waves; collect each Step 1's file list
   and keep going.
2. As each Step 1 returns with tests passing, tick its `- [ ]` → `- [x]` in
   `specs/$1/tasks.md` yourself. Sub-agents never edit tasks.md — parallel
   agents writing one file lose each other's updates.
3. After a wave that ran in parallel, run the project's **full** test suite
   once (output to a temp file; read it only on non-zero exit). Parallel
   agents only ran their own tests, so this is where cross-sub-task breakage
   shows up.
4. When the group's last wave is done, run Steps 2-5 **once** for the whole
   task.

Tasks run one at a time, never in parallel with each other: the per-task
review and commit depend on a working tree that only holds that task's changes.

If a Step 1 reports failing tests or a blocker, or the post-wave full suite
fails, start no further waves in this group, let any still-running agents
in the current wave finish, and run Steps 2-5 on what was done, so no code
is left unreviewed. Step 4 still refuses to commit on red tests.

### Wave Planning (per task group)
A set of unchecked sub-tasks in the group runs as one **parallel wave** only
when every check below holds. Otherwise each runs alone, in tasks.md order.
Fail closed: when unsure, run sequentially.

1. Each one is marked `(P)`.
2. Each one has a `_Files:_` line listing the paths it creates or modifies.
   A missing `_Files:_` line means unknown footprint → that sub-task runs alone.
3. No path appears in two sub-tasks' `_Files:_` lists. Compare whole paths,
   exactly as written.
4. None of them names another sub-task in the wave as a prerequisite (in a
   detail bullet like "Requires 1.2" or "tests 1.1's module"), and none of
   them tests a file another sub-task in the wave creates.
5. At most 4 sub-tasks per wave. Split a larger set into consecutive waves.

Order: run sequential sub-tasks that come before a parallel set first, so its
prerequisites exist. Before launching a wave, print the plan in one line, e.g.
`task 3: 3.1 → [3.2 ∥ 3.3 ∥ 3.4] → 3.5`, with the reason any `(P)` sub-task
was held back (`3.5: no _Files:_`).

### Step 1 — Implement (per sub-task)
Launch every sub-task in a wave in **one message** with multiple `Task` calls
so they run concurrently. A sequential sub-task is a wave of one.
```
Task(
  subagent_type="spec-tdd-impl-agent",
  description="Execute TDD implementation for sub-task {subtask_number}",
  prompt="""
Feature: $1
Spec directory: specs/$1/
Target tasks: {subtask_number}
Test scope: {own | full}
Test output file: {unique temp path, e.g. <scratchpad>/spec-impl-$1-{subtask_number}.txt}

File patterns to read:
- specs/$1/*.{json,md}
- .claude/steering/*.md

TDD Mode: strict (test-first)
"""
)
```
`Test scope: own` for a sub-task in a parallel wave (the full suite runs after
the wave); `full` for one running alone.

### Step 2 — Review (once per task)
After the group's last sub-task, invoke `spec-refactor-agent` once against the
union of files touched by all of that task's sub-tasks. Never skip it, even for
small tasks. The impl agent does not review its own work; this is the only
review.
```
Task(
  subagent_type="spec-refactor-agent",
  description="Review task {task_number} implementation",
  prompt="""
Feature: $1
Task: {task_number} (sub-tasks: {subtask_numbers})
Files touched: {union of file lists from each Step 1 summary}

Review for reuse, simplification, efficiency, security, error handling, and
boundary conditions. Fix confirmed issues and re-run tests.
"""
)
```

### Step 3 — Choices Ledger Audit (once per task)
Run `/kiro:audit-choices $1` (or invoke `Skill("auditing-spec-choices")`
directly), scoped to this task's sub-tasks.

This runs **per task**, not once at the end. Waiting until the feature closes
means auditing a session trace that has already been compacted away and subagent
reports that no longer exist — the evidence is gone precisely when you need it.

It changes no code and never blocks: `needs-user` entries carry reversible
provisional calls so an unattended run completes with an open ledger. Skip it
only when the pass produced no code.

Feed the result back into this command's gates: entries clustering on one slice
means reslice it, and a pass heavy with `needs-user` means the Decision-Budget
Gate above should have failed.

### Step 4 — Commit (once per task)
If Step 2's tests pass, make one commit for the whole task — code only, staged
by explicit path from the Step 2 file list (never `git add -A`). Leave
`specs/`, `.claude/` and other gitignored harness output out. Message:
`feat($1): task {task_number} — {task title}`, listing the sub-task numbers in
the body. If tests fail, do not commit: surface the failure and stop.

### Step 5 — Checkpoint (once per task)
Show the task's sub-task summaries, review findings, ledger counts and commit
hash to the user before the next task's first Step 1 starts.

## Display Result

After the last task group completes its Step 5, if every task in
`specs/$1/tasks.md` is now `- [x]`, spawn `validate-production-agent` with the
feature name and all files touched this pass, and list any CRITICAL findings
and human attestation items prominently. Skip this when tasks remain pending.

Then show the
aggregated choices-ledger counts across all tasks run this pass
(`sound` / `unsound` / `needs-user`) with the `needs-user` entries in full, then
provide next step guidance:

### Task Execution

**Execute specific task(s)**:
- `/kiro:spec-impl $1 1.1` - Single task
- `/kiro:spec-impl $1 1,2,3` - Multiple tasks

**Execute all pending**:
- `/kiro:spec-impl $1` - All unchecked tasks

**Close out the feature**:
- `/kiro:audit-choices $1 --close` - Resolve open `needs-user` calls and consolidate the ledger before calling the spec done

**Before Starting Implementation**:
- **IMPORTANT**: Clear conversation history and free up context before running `/kiro:spec-impl`
- This applies when starting first task OR switching between tasks
- Fresh context ensures clean state and proper task focus
