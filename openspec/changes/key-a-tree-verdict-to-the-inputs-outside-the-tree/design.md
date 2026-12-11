## Context

`Gatehouse.Verdicts.fetch/3` (`packages/gatehouse/lib/gatehouse/verdicts.ex`) filters the record by tree and gate and returns the last row. Every reuse of a verdict goes through it, so one comparison there reaches every reader.

## Evidence

- `packages/gatehouse/lib/gatehouse/verdicts.ex`, `fetch/3`: matches `tree`, `gate` and a status other than `inconclusive`, nothing else.
- `packages/gatehouse/lib/gatehouse/commit_gate.ex:37`: a green from `fetch/3` passes the commit with `precommit: passed on tree <short>` and runs no step.
- `packages/gatehouse/lib/gatehouse/step_key.ex`, `build/2`: the step key holds `System.version/0`, `System.otp_release/0` and the code of the step's modules; the tree verdict holds none of them.
- RESHER main, its root mix.exs, lines 192 to 219: Lagrange is a git dependency pinned by `ref:` in `mix.lock`, and `LAGRANGE_PATH` points the packages at a local checkout outside the tree.
- RESHER main, its root .gatehouse.exs, lines 6 and 52: settings read `RESHER_BASE_REF` and `RESHER_LOOP_PUSH`.
- `packages/gatehouse/lib/gatehouse/config.ex`, `@knobs`: `GATEHOUSE_TIERS` ("off adds no tier needs to the steps"), `GATEHOUSE_FLAKE_BUDGET` ("off turns the flake budget's failures into reports"), `GATEHOUSE_TIME_BUDGET`, `GATEHOUSE_ALL`, `GATEHOUSE_CLOSURE` and `GATEHOUSE_WARNS_AHEAD` each change what a run judges.

## Decisions

- D1. The digest is SHA-256 over four parts, each named: `lock`, the bytes of `mix.lock` at the checkout's root (empty when absent); `settings`, `inspect/1` of `Gatehouse.Config.read/1` with the root's path replaced by `<root>`, so a shadow worktree and its checkout agree (an unreadable file gives its error text); `code`, for each module of the `:gatehouse` application whose source file is not a path of the judged tree, its source digest as `Gatehouse.StepKey.codes/1` reads it; `env`, the Elixir and OTP releases and the six knobs of the proposal, unset as empty.
- D2. Code inside the tree is left out of `code`: the tree hash already holds it, and in the Lagrange repository every worktree compiles its own copy, so a lane's verdict read from another worktree of the same tree keeps its digest.
- D3. `fetch/3` takes the tree's last row as today and returns it only when its `inputs` matches; a matching older row does not revive. The pre-commit hook's check after the gate (`priv/githooks/verdict-green.exs`) reads the last row, so the two agree.
- D4. A row without `inputs` is read as today. The host pass of `priv/mix/gate_slot.exs` and the seat rows of the loop host's `lagrange-mix` are written outside Elixir and cannot compute the digest; refusing them would rerun every offloaded gate here.
- D5. `GATEHOUSE_BASE`, `GATEHOUSE_LOCAL_ONLY` and `GATEHOUSE_ACTOR` are not in `env`: the base is already a field of a precommit row and judged at push (`testing/FR-1234`), and the other two choose where and for whom a gate runs, not its result. The commit hook sets them for its gate VM, so keying on them would split the test VM's record from the hook's.

## Risks

- A seat's row carries the seat's digest; a seat whose environment differs from the checkout's no longer passes the checkout's commit, and the gate runs here. That is the gate the checkout would have run.
- A module of another Lagrange package that a product's gate runs (not `:gatehouse`) changes the digest only through `mix.lock` or the settings, not through a `LAGRANGE_PATH` edit.
- A shadow worktree reads its own root, so its `mix.lock` is the tree's: an unstaged lock edit in the checkout is seen by the hook's first read, not by the shadow's. The settings and the environment are the same in both.
- A record holding rows of this change and rows without `inputs` keeps trusting the old ones until a new run on that tree.

## Forward review

### Related changes

- `key-a-verdict-to-the-state-its-steps-read` (approved, `gates/FR-1593`): the red side of worktree state; independent.
- `key-each-gate-step-on-its-own-inputs` (approved): the step cache; this change does not touch it.

### Options

Two-way door: drop the comparison and every row reads as today.

### Load and time budget

One `git ls-tree` and the source digests of the `:gatehouse` modules outside the tree per `record/2` and `fetch/3`; a few tens of milliseconds.

### Complexity

One private digest function and one comparison in `fetch/3`.

### Resource bounds

One more 64-character field per row.

### Recursion and re-entry

None.

### Failure and degraded mode

An input that cannot be read is digested as its error text: the digest still compares, and the gate runs when it differs.

### Security and tenancy

No gate is skipped: a mismatch runs the full gate.

### Public interface

`inputs` in a verdict row.

### Observability

The row holds `inputs`; a mismatch prints nothing more than a run of the gate.

### Second and third step

None.
