## Context

Written on 2026-12-29, after the code landed in 289345ab2e, from the proposal and that code; the change is still a draft. On 2026-12-22 every `repair-main` first prompt on host 178 opened at 286-290k tokens (max 327k) against 24k/28k/35k (p10/p50/p90) for ordinary ones. Of the 292,012 characters of `repair-main-a948e4842-2`, 288,876 were the branch log since a stale `origin/green`.

## Goals / Non-Goals

Goals: no prompt grows with the repository, a log, a diff or a note; a loop on main starts from main; a repair task's check command runs in the checkout it is given to.

Non-Goals: the other readers of `origin/green`, a larger `session_tokens`, a new setting, a module that trims a finished prompt.

## Decisions

- Each part is cut where it is built, not in the finished prompt: only its builder knows which command or path shows the rest.
- A list shows 20 items that share 6000 characters, then the count of the others and where they are read (`Lagrange.Loop.Prompt.bullets/2`).
- The handoff's log leaves out merges and a merged base's commits (`--first-parent --no-merges`), so it holds the branch's own work.
- A loop on main starts from main. `origin/green` was 3997 commits behind, and a generated repair change is absent on both refs, so the comparison that chose the start could not see the difference.

## Risks / Trade-offs

- A cut can hide the line a coder needs. The cut says so and names where the whole is read, at the cost of one more tool call.
- A loop can start on a red main. The landing still proves its merged tree.

## Forward review

### Related changes

`start-from-green-only-while-dependencies-match`, `stabilize-the-loop-and-main-gate` (`testing/FR-1189`), `pin-each-loops-inputs-at-its-start` (`coding-loop/FR-298/S7`) and `end-a-coder-turn-at-its-own-tests` (`coding-loop/FR-2067`) hold text this change supersedes; the proposal lists each part.

### Options

Two-way door: the bounds are module attributes and the start point is one function. Trimming the finished prompt was the other option; it cannot name where a cut part is read. A larger session budget was rejected: it pays for a log no task needs.

### Load and time budget

The handoff runs one `git log -n 20` and one `git rev-list --count` in place of a whole log. The tested limit is 40,000 bytes a prompt; ordinary first prompts opened at 35k tokens at p90.

### Complexity

Four small functions in `Lagrange.Loop.Prompt` that the existing builders call; no new module and no setting.

### Resource bounds

A list: 20 items in 6000 characters. A task: 8000 bytes, a person's answer 8000, a note 3000, an output 2000.

### Recursion and re-entry

A continue prompt carries the earlier sessions' notes, so notes could pile up over continues; each is cut to its bound.

### Failure and degraded mode

When git cannot read the log the handoff says "(no log)" and the prompt is still sent. A cut inside a character drops its partial bytes.

### Security and tenancy

No tenant data is involved. A repair task no longer names the proving host's checkout path.

### Public interface

None outside `lagrange_loop`.

### Observability

The `start_context` field of each `turn` event. Live check after the roll-out: the next `repair-main` turn opens under 40000.

### Second and third step

None planned. The other readers of `origin/green` stay as they are.
