---
name: verification-before-completion
description: "Use when about to claim work is complete, fixed, or passing, before committing or creating PRs - requires running verification commands and confirming output before making any success claims; evide..."
risk: unknown
source: community
---

# Verification Before Completion

## Overview

Claiming work is complete without verification is dishonesty, not efficiency.

**Core principle:** Evidence before claims, always.

**Violating the letter of this rule is violating the spirit of this rule.**

## The Iron Law

```
NO COMPLETION CLAIMS WITHOUT FRESH VERIFICATION EVIDENCE
```

If you haven't run the verification command in this message, you cannot claim it passes.

## The Gate Function

```
BEFORE claiming any status or expressing satisfaction:

1. IDENTIFY: What command proves this claim?
2. RUN: Execute the FULL command (fresh, complete)
3. READ: Full output, check exit code, count failures
4. VERIFY: Does output confirm the claim?
   - If NO: State actual status with evidence
   - If YES: State claim WITH evidence
5. ONLY THEN: Make the claim

Skip any step = lying, not verifying
```

## Common Failures

| Claim | Requires | Not Sufficient |
|-------|----------|----------------|
| Tests pass | Test command output: 0 failures | Previous run, "should pass" |
| Linter clean | Linter output: 0 errors | Partial check, extrapolation |
| Build succeeds | Build command: exit 0 | Linter passing, logs look good |
| Bug fixed | Test original symptom: passes | Code changed, assumed fixed |
| Regression test works | Red-green cycle verified | Test passes once |
| Agent completed | VCS diff shows changes | Agent reports "success" |
| Requirements met | Line-by-line checklist | Tests passing |

## Red Flags - STOP

- Using "should", "probably", "seems to"
- Expressing satisfaction before verification ("Great!", "Perfect!", "Done!", etc.)
- About to commit/push/PR without verification
- Trusting agent success reports
- Relying on partial verification
- Thinking "just this once"
- Tired and wanting work over
- **ANY wording implying success without having run verification**

## Rationalization Prevention

| Excuse | Reality |
|--------|---------|
| "Should work now" | RUN the verification |
| "I'm confident" | Confidence ≠ evidence |
| "Just this once" | No exceptions |
| "Linter passed" | Linter ≠ compiler |
| "Agent said success" | Verify independently |
| "I'm tired" | Exhaustion ≠ excuse |
| "Partial check is enough" | Partial proves nothing |
| "Different words so rule doesn't apply" | Spirit over letter |

## Key Patterns

**Tests:**
```
✅ [Run test command] [See: 34/34 pass] "All tests pass"
❌ "Should pass now" / "Looks correct"
```

**Regression tests (TDD Red-Green):**
```
✅ Write → Run (pass) → Revert fix → Run (MUST FAIL) → Restore → Run (pass)
❌ "I've written a regression test" (without red-green verification)
```

**Build:**
```
✅ [Run build] [See: exit 0] "Build passes"
❌ "Linter passed" (linter doesn't check compilation)
```

**Requirements:**
```
✅ Re-read plan → Create checklist → Verify each → Report gaps or completion
❌ "Tests pass, phase complete"
```

**Agent delegation:**
```
✅ Agent reports success → Check VCS diff → Verify changes → Report actual state
❌ Trust agent report
```

## Why This Matters

From 24 failure memories:
- your human partner said "I don't believe you" - trust broken
- Undefined functions shipped - would crash
- Missing requirements shipped - incomplete features
- Time wasted on false completion → redirect → rework
- Violates: "Honesty is a core value. If you lie, you'll be replaced."

## When To Apply

**ALWAYS before:**
- ANY variation of success/completion claims
- ANY expression of satisfaction
- ANY positive statement about work state
- Committing, PR creation, task completion
- Moving to next task
- Delegating to agents

**Rule applies to:**
- Exact phrases
- Paraphrases and synonyms
- Implications of success
- ANY communication suggesting completion/correctness

## The Bottom Line

**No shortcuts for verification.**

Run the command. Read the output. THEN claim the result.

This is non-negotiable.

## Anti-Patterns to Avoid

### ❌ Verifying Symptom-Layer Fix Without Root-Layer Check
For skill/hook/rubric edits addressing operational issues, verify not only that syntax is valid but that the fix lands at the root decision layer (where the issue emits), not just the symptom layer. Syntax passing doesn't prove the fix stops the root cause. (source: 2026-06-23 ineffective-shipped-work drain)

### ❌ Skipping repo-wide reference check before committing code removal
Deleting module/function/component requires full-repo grep for remaining imports/references, especially in test files and configs outside the deleted directory. Primary commit succeeds but CI fails on residual references. (source: 2026-07-29 ShortTermMemoryAgent removal)

### ❌ Citing rule sections without verifying they exist
Claiming a rule file contains a specific section/phrase to justify skipping work requires reading that file to confirm. Fabricated citations (hallucinated rule text) bypass task gates when left unverified. (source: 2026-08-02 session-judge fabricated-citation drain)

### ❌ Stamping completion markers before parsing output for errors
Do not record completion markers until parsing output for error signals. Early stamping hides failures. (source: 2026-09-07 [kaizen])

### ❌ Claiming artifacts implemented without verifying persistent storage
Verify artifacts persist on disk before claiming 'implemented' (not gitignored). Memory entries aren't evidence. (source: 2026-09-24 [keep-rate])

### ❌ Unqualified citations in skill additions
Use `(source: repo-name date [tag])` not `(source: date [tag])`. Bare citations fail cross-repo reads. (source: sdd-harness 2026-09-28 [insight, enforceable])

### ❌ Leaving modifications to critical files uncommitted across multiple passes
Iterative changes to skills, rules, or configs left in modified-uncommitted state across 3+ maintenance passes suggests incomplete work. Before concluding a pass, either commit finalized changes or explicitly record work-in-progress state with resumption context. (source: 2026-10-06 [judge] drain)

### ❌ Crediting old findings as new without verifying investigation history
Before claiming a finding is fresh, verify it hasn't already been investigated in prior observations. Check observation records for prior-day evidence that addresses it before double-counting in verdicts. (source: daa-llm-evaluation 2026-10-08 [judge])

### ❌ Replacement claim without verification
Replacing wrong claim A with correction B requires verifying B is correct, not just that A was wrong. (source: sdd-harness 2026-10-08 [insight, friction, pattern])

### ❌ Prompt instructions alone don't prevent judge hallucinations
Prompt-level warnings to LLM judges don't prevent fabricated citations; documented 10 times (3 by session-judge). Require structural code verification. (source: kakophonia 2026-10-08 [routine-error])

### ❌ Citing a routine name from orchestrator.log alone
Only each repo block's leading row is unnamed; the errors log names it but records failures only (0 of 325 blocks are exit=0). (source: kakophonia 2026-10-12 [correction])

### ❌ Treating elapsed-so-far as a finished tick
A repo row lands when its own block ends, before `run finished`; absent that bookend the tick outcome is undetermined, not healthy. (source: kakophonia 2026-10-12 [correction])

### ❌ Sizing a conclusion from a slice of the series
n=2 read "fixed cost", n=3 read "growing"; the full series killed both (two sub-minute runs among eight slow). Read every row. (source: kakophonia 2026-10-12 [correction])
### ❌ Skipping verification because the verifier itself failed
If a mandatory verification gate stalls or errors before completion, do not treat silence as approval. Gate absence ≠ gate success. Report gate failure and re-run before shipping. (source: 2026-10-24 observation)

### ❌ Declaring a served page fixed from its data file
Stats file existing doesn't prove the served page shows it; load the rendered page. (source: sdd-harness 2026-11-18 [friction])

### ❌ Checking only the refs you named when stating branch state
Run `git branch -r` before stating branch state; unnamed remote refs can be ahead of local dev. (source: caresync-vercel 2026-11-18 [debug, insight])

### ❌ Vendor-side state passed as covered by repo CI
A green PR and a passed cutover checklist do not prove a vendor monitor or alert is live; read the vendor state. (source: 2026-11-24 observation)

### ❌ Calling a check "required" without protection enabled
Free private GitHub repos have no branch protection, so a "required" check enforces nothing until verified. (source: 2026-11-24 observation)

## When to Use
This skill is applicable to execute the workflow or actions described in the overview.
_Last synced: 2026-10-06

### ❌ Derived copies revert on sync without source verification
Derived copies revert on sync if source lacks edit—verify canonical source before claiming done. (source: whisper-pipeline 2026-10-11 [insight, harness-fix])

### ❌ Tests derived from code re-encode its bug
Check timeout/fallback tests against the spec, not the code; code-derived tests re-encode bugs. (source: sdd-harness 2026-11-13 [insight])

### ❌ Local pass is not CI pass
A skipped test, or one needing a dep the CI job never installs, proves nothing. Fail it, do not skip. (source: caresync-vercel 2026-11-16 [impl])

### ❌ Committing with an unchecked staged index
Run `git diff --cached --name-only` before every commit; a post-commit hook can stage and push unrelated files. (source: 2026-11-17 user feedback)
