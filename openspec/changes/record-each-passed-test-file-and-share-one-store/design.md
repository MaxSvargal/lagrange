## Context

`Gatehouse.Tests.Recorder` is the ExUnit formatter that records passes. Its
`finish/1` runs once, on `{:suite_finished, _}` when the run was not
interrupted. ExUnit sends `{:module_finished, _}` per test module; a file may
define several modules, and `mix test` runs modules while it still compiles
other files.

## Decisions

### D1. Record a file when every module it defines is loaded and finished

On `{:module_finished, _}` the file goes into a pending map with the time.
A `:flush` tick each second takes files pending for a second or more. A
file is done when the count of `defmodule` lines in its source is at most
the count of loaded modules whose compile source is that file, and every
loaded ExUnit case module of it (`__ex_unit__/0` exported) has finished.
The count guards a file whose first module ran while the rest still
compiled; a `defmodule` inside a string over-counts, which only defers that
file to the end of the suite. A done file with no failure and a pass is
recorded with the same code as at the end (environment, key or parts).

### D2. A file recorded early and failing later

Only a file whose key had no pass before the run joins `recorded`. At the
start of `finish/1`, each file in `recorded` that ended with a failure loses
its key and its failed parts' keys, before misses are computed, so it is no
closure miss. A key that passed before the run and fails now is still a miss
(`testing/FR-004`).

### D3. One store per repository on the loop host

The shared directory's plain entries (`passes`, `skipped`, ...) stay the real
directories `deployment/FR-545` creates and the 93415 passes already live
in. Every name a run may use links to them: the clone's
`.git/<prefix>-<n>` and SHARED's `<prefix>-<n>`, where `<prefix>` is the
clone's `tests: [store:]` minus `-passes`. A real directory found in either
place is moved aside, replaced by the link and merged with `mv -n`, so a
pass already in the plain entry wins and nothing is lost. The converge runs
the helper on each account's loop checkout; slot worktrees share that
checkout's git common directory, so they follow.

## Risks

- A run that writes through a link while the helper merges: the rename
  aside happens first, so a write lands either in the aside directory (then
  merged) or through the new link.
