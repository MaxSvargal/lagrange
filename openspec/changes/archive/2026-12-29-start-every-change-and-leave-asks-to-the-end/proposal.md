## Why

Owner 2026-12-22, verbatim: "Почему просто не доделать задачу а вопросы задавать в конце? Я уверен 99% из них не критичные и можно принять решение автоматически. Зачем держать блокировки файлов вообще? Убери это! Просто мержим в поездах." (Why not finish the task and ask the questions at the end? 99% of them are not critical and can be decided automatically. Why hold file locks at all? Remove them. We just merge in trains.)

On 2026-12-22 at 05:00Z the RESHER loop on 178 had 67 startable changes and its watch printed "started [], waiting 168": 4 of its 15 slots were held by runs whose agents had ended and that waited hours on asks, and their `shape:` and `path:` locks (`Resher.Parties.Counterparty`, `docs/screens/*.md`, `priv/repo/migrations`) kept every other change from starting. The admission locks came from `Lagrange.Loop.Locks` (`packages/lagrange_loop/lib/lagrange/loop/locks.ex:1`), read by the watch's start rule and by `Lagrange.Loop.Claims.check/3`.

## What Changes

- **No admission lock.** No `shape:`, `path:`, `req:` or `exclusive` lock keeps a run, an answer or a claim from starting; overlapping work merges at the serial landing, which already merges main into the branch. `coding-loop/FR-402` is removed; `coding-loop/FR-403` now says every start path takes an overlapping change. A claim stays an ownership record (`coding-loop/FR-241`).
- **No run holds its slot on an ask.** A task blocked on a product or person question parks with its ask, the run goes on with the next task of the change and frees its slot at its end; a later answer starts a new run (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:910`, existing). A harness fault whose gate already ran again (`:harness`, `:slot`) parks its task and the run goes on instead of ending. A base merge that conflicts only on ignored build output drops those paths and merges at once (`coding-loop/FR-364`). An overflow keeps its existing settle decision.
- Superseded in open changes, for the orchestrator to carry at their archive: `coding-loop/FR-10465` (`retry-machine-faults-without-a-person`: a harness fault no longer ends the run), `coding-loop/FR-016` S1, S2 and S8 (`start-a-loop-when-a-change-is-approved`: no shape or exclusive wait), `coding-loop/FR-10323` S1 (`end-a-runs-processes-and-locks-with-it`: no overlap race left), `coding-loop/FR-2050` (`claim-no-path-lock-on-a-union-merge-file`) and `coding-loop/FR-10153` (`claim-only-what-a-change-writes`): no `path:` lock exists to narrow; `loop: [shared_paths:, exclusive_paths:]` are read by nothing and still load.

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-402` removed, `coding-loop/FR-403` and `coding-loop/FR-364` modified.

## Non-Goals

- New settings or a new mechanism: the landing's merge and the runner's existing decisions are reused.
- The `shape:` marks a loop records for its finish `shape` commands and the lease check.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/locks.ex`, `claims.ex`, `watch.ex`, `config.ex`, `seat.ex`, `claim_auto.ex`, `lib/mix/tasks/lagrange.loop.ex`; tests `locks_test.exs`, `claim_check_test.exs`, `claims_race_test.exs`, `claims_test.exs`, `line_affinity_test.exs`, `batch_property_test.exs`, `priority_test.exs`; deleted `claim_derivation_test.exs`, `dir_claim_test.exs`, `shared_path_lock_test.exs`.
