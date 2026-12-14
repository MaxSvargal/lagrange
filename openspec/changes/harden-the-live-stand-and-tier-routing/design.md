## Context

`Live.turn/2` (`packages/lagrange_loop/lib/lagrange/loop/stand/live.ex:77`) wraps the agent adapter and charges each call as its usage arrives. The CLI adapter already accepts `max_budget_usd` in the model entry (`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:387`). The runner builds each turn's entry in `coder_entry/2` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2959`) and applies tunings through `Tuning.apply/2`.

## Decisions

### D1. The cap goes in before the turn

`Live.turn/2` sets `max_budget_usd` to the budget less the spend so far, so the CLI ends a turn at the cap and the after-the-fact check stays as the backstop. Each call is priced by its own model when the call carries one, else the request's.

### D2. A tuning sees every turn of its role

`Score.settings/1` records each value a role's turns read, not the last. `Tuning.settle/1` matches a run when the tuned value is among them. A tuning open past a window with no matching run ends as `tuning_reverted`, with the reason "no matching runs".

### D3. A tuned model is a full entry

`Tuning.apply/2` replaces `window`, `max_output` and `max_budget_usd` with the tuned model's figures from `Lagrange.Models`, keeping the entry's own value only when the model has none. The runner reads the settings once per turn and passes them to every `coder_entry` call of the turn.

### D4. A given run is closed by its gate task

`gate_run?/2` is false when the task has a `given` run or a running run, so the model path resumes it. This keeps one run per task; the alternative, reusing the run in `gate_close`, spreads run handling over two paths.

### D5. Held families only matter to model tasks

`family_held/2` returns nothing for a task for which `gate_run?/2` is true.

### D6. A text limit reads its family from the text

The family comes from the same lookup the event path uses, `Lagrange.Models.limit_family/1`, over the words of the text.

### D7. Stub scripts quote paths

The stand's `fakes/1` writes each path into its scripts single-quoted with embedded quotes escaped.

## Risks / Trade-offs

- [A cap that is too tight ends a turn early] -> the cap is the remaining budget, the same bound the backstop enforced.
- [Reverting a tuning with no runs] -> the revert restores the old value, so no run is worse off.

## Forward review

### Related changes

- Builds on the live stand of `score-and-tune-the-loop-on-live-runs` and the tier routing of `coding-loop/FR-2157`.

### Options

Two-way door: each fix is local to one module and reverts with its commit.

- **Reuse the answered run in `gate_close`.** Rejected: two paths would own run reuse.
- **Match tunings by last turn only.** Rejected: tier routing makes the last turn the wrong witness.

### Load and time budget

No added call. The settings read drops from one per `coder_entry` call to one per turn.

### Complexity

Linear in the turns of a run.

### Resource bounds

None added.

### Recursion and re-entry

None.

### Failure and degraded mode

A model with no figures in `Lagrange.Models` keeps the entry's own.

### Security and tenancy

No change. Quoting paths removes a shell-parsing hazard.

### Public interface

None.

### Observability

A tuning ended for lack of runs records its reason in its event.

### Second and third step

Price each call of a live run from the model the stream reports, so a mixed run can show its cost per model. Then let a tuning trial pick its candidate from the measured cost per landed change of the catalog runs.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/stand/live.ex:77`,
`packages/lagrange_loop/lib/lagrange/loop/stand/tuning.ex:26`,
`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2239`,
`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:266`.
