## Evidence

MEASURED 2026-11-23, read only, from `lagrange_loop_dev1` (`task_runs`,
`events`) and the RESHER loop root's `main` reflog. Times UTC.

| Run | Change, task | Answer | Base before | Event after |
|---|---|---|---|---|
| 9a72bf2c | 203, 1.1 | 11-22 22:00:59 "contract.yaml of 203 is on main since 94bfb713; merge main" | main a5c0ed02 (status approved, approved contract not yet there) | `verdict` waiting, same ask, 1 s later; no `base_merged` |
| 9a72bf2c | 203, 6.1 | 11-22 22:01:27, same claim | a5c0ed02 | `verdict` waiting, 1 s later |
| 9a72bf2c | 203, 1.1 | 11-23 05:00:17 "main d76cfa2a holds everything" | a5c0ed02 | `base_merged` a5c0ed02 to d76cfa2a |
| 9a72bf2c | 203, 6.1 | 11-23 05:08:18 | d76cfa2a | `base_conflict` kind kept, `tasks.md` |
| f0ce5641 | 217, 4.1 | 11-23 05:13:23 | a5c0ed02 | `base_merged` to d76cfa2a; 06:03 parks: contract is a proposal, not approved |
| 00b9075f / 58bdefeb | 220, 1.1 and 2.1 | 11-23 06:02 and 06:07 | d76cfa2a | `base_merged` to 47455a80; 06:06 parks: the approval wrote no `contract.yaml` |

- The RESHER root's local `main` moved a5c0ed02 (11-22 04:17) to 6c442acb
  (11-23 04:10, approved 203 `contract.yaml`) to d76cfa2a (04:16) to
  47455a80 (06:07), each by `fetch . refs/remotes/origin/main:refs/heads/main`.
- Orchestrator unit wall times on dev1 the same day: commands that record
  only, 4 to 26 s; `status`, 57 to 149 s; answers that ran the coder's turn
  in the unit, 302 to 2021 s (`journalctl _UID=1000`, `orch-rs-*`).

## Decisions

### D1. The park keeps its base commit

`parked_on_base/3` and the waiting verdict record `base_at_park`, the
commit `st.brings` named when the run parked. The watch compares it with
the base now by `git diff --quiet BASE_AT_PARK BASE -- openspec/changes/CHANGE`.
The change directory is the signal because an approval, a contract, a
person's commit for a person task and a rewritten task all land there.
A base move elsewhere does not answer the run.

### D2. The answer is a decision, not a new path

The rule writes a decision through `Decide.decide/4` with actor
`rule:base-changed`, the same shape `rule:NAME` answers already have
(`coding-loop/FR-364`), so delivery, the coder's turn, the bring of the
base and the inbox withdrawal stay as `coding-loop/FR-462` has them. The
decision text names the commits (`git log --format=%h %s
BASE_AT_PARK..BASE -- openspec/changes/CHANGE`, at most five) and says the
base is merged before the turn.

### D3. Once per run and base commit

The rule records `{run, base}` in the decision; a second tick at the same
base answers nothing. A run that parks again after the answer carries the
new base as `base_at_park`, so only a later change of its directory answers
it again.

### D4. `bring_base/4` reports what it did

Its silent branches (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1080-1085`) return `{:current, base}` or
`{:skipped, reason}`; the caller records the event and adds one line to
the turn's prompt: `base: main at SHORT, merged from SHORT`, `already in
the branch`, or `not brought: REASON`.

## Risks

- A run whose own landed work changes its directory on the base (a ticked
  `tasks.md` from a person commit) is answered once. Accepted: that is a
  base change the run should see.
