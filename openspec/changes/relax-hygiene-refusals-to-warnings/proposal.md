## Why

The owner, 2026-12-18 in chat, answering "which blocks to relax: a) all the hygiene from the list and today's three cases (recommended)": «Ок, расслабляй». The rule (CLAUDE.md, "The user rule"): never refuse an action over a defect the platform can tolerate, record or repair; refuse only on lost data, broken tenant isolation, a wrong charge or a security hole. Lane lgrelax-1218 inventoried the hooks and steps that refuse a commit or a push over hygiene; this change turns the ones in the hooks into a warning or a repair.

Today (base bfe61c4dee9, merged to 23c361ba3ae):

- `packages/gatehouse/priv/githooks/commit-msg:62-117`: a subject over 72 characters, ending in a period, lowercase, in the past tense, a placeholder, a line two that is not blank and a body line over 72 columns each refuse the commit.
- `packages/gatehouse/priv/githooks/pre-commit:74-82`: a partly staged, unformatted Elixir file refuses the commit (`verification/FR-1101` of `remove-the-places-agents-get-stuck`).
- `packages/gatehouse/priv/githooks/pre-commit:279-292`: a person's task (`GATEHOUSE_PERSON_TASK`, the approve commit) run in an agent session runs the guards as that agent, so `readonly` refuses the approval it exists to write.
- `packages/gatehouse/priv/githooks/pre-commit:231-235`: a step waiting on the build lock past `GATEHOUSE_LOCK_WAIT_S` (300 s) is ended and the commit refused (`testing/FR-2142` of `bound-a-commit-hooks-build-lock-wait`), although the holder is usually a live gate that frees it minutes later.
- `packages/gatehouse_openspec/priv/claude_plugin/scripts/precommit.sh:75-97`: a commit on a commit with a red precommit verdict is refused (`testing/FR-1033`); a session with no actor is graded as an agent, the orchestrator's included.
- `packages/gatehouse/priv/githooks/pre-push:88-107`: a branch push whose `mix openspec.check` finds anything is refused, after one retry (`gates/FR-066` of `check-a-pushed-tree-once-and-retry-a-bare-failure`); the same check blocks again at landing.

## What Changes

- **`gates/FR-1994`: commit-message style warns.** Each style finding is printed as `commit-msg  warning:` with its fix line and refuses nothing. The repair (`verification/FR-1208`) still folds and capitalises. Still refused: an empty subject, the `text: [cyrillic:]` rule as `.gatehouse.exs` sets it, and a hand-written `Approved-By:` (`verification/FR-9140`).
- **`gates/FR-1995`: a partly staged file is formatted in the index.** The hook formats the staged copy alone and writes it back to the index; the working copy keeps its unstaged edits. A copy the formatter cannot read is committed as staged with a warning.
- **`gates/FR-1996`: a person's task commits as the person.** With `GATEHOUSE_PERSON_TASK` set, the lane guards run with `GATEHOUSE_ACTOR=orchestrator`, so they report.
- **`gates/FR-1997`: a held build lock is waited on.** Each `GATEHOUSE_LOCK_WAIT_S` with no output past Mix's lock line prints a status line naming the holder and the wait so far; the step is ended and the commit refused only after six such bounds (30 minutes at the default).
- **`gates/FR-1998`: a branch push prints its openspec findings and goes on.** A push to a branch that is neither trunk nor `draft/*` exits 0 when `mix openspec.check` finds anything, naming the exit; the check blocks at landing. A draft head is still refused (`verification/FR-1429`). The retry of a bare failure is dropped: nothing is refused to retry.
- **`testing/FR-1033` modified: a red parent warns; an orchestrator session reports.** The plugin's hook prints the red parent's verdict as a warning and lets the commit go on; an inconclusive parent's check failing in the checkout warns the same way. A session with `LAGRANGE_ORCHESTRATOR=1` runs the guards with `GATEHOUSE_ACTOR=orchestrator`.

Kept hard, untouched: an actor's commit on the base branch (`verification/FR-1003`), the trunk push's record and tree check (`testing/FR-1190`, `testing/FR-1403`), a hand-written `Approved-By:`, the prepush grant, `forbidden_env`, the approve rules, `hotfix.land` without `--skip-tests`, `readonly` and `test_integrity` for an agent, `sobelow` and the tenancy steps.

## Non-Goals

Left to later changes of this lane's list (see its report): whole-tree hygiene at commit and `base_red: :land` in the hook (1), ceilings (4), `openspec.check` severities outside landing (6), the plan check's token estimate (7), readonly passing an AST-unchanged edit (8, second half), preflight's strict validate (10), `exclusive` claims (11, first half), and the RESHER alias and `loop_gates.ex`.

## Supersedes

`verification/FR-1101`'s refusal of a partly staged file and `verification/FR-1100`'s style refusals (`remove-the-places-agents-get-stuck`, open), `testing/FR-2142`'s refusal at the first bound (`bound-a-commit-hooks-build-lock-wait`, approved, open) and `gates/FR-066`'s retry and refusal of a branch push (`check-a-pushed-tree-once-and-retry-a-bare-failure`, open). When this change lands first, those changes take its text before they archive.

## Capabilities

### Modified Capabilities

- `gates`: adds `gates/FR-1994` to `gates/FR-1998`, modifies `testing/FR-1033`.
- `gate-lessons`: modifies `verification/FR-1106` (its scenario S1 now uses a refusal that remains).
- `verification`: modifies `verification/FR-1208` (its scenario S2 warns of a one-token subject instead of refusing it).

## Impact

`packages/gatehouse/priv/githooks/{commit-msg,pre-commit,pre-push}`, `packages/gatehouse_openspec/priv/claude_plugin/scripts/precommit.sh` and their tests.
