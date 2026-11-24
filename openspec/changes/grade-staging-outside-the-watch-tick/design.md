## Evidence (MEASURED 2026-11-24)

Added by the loop architecture review of 2026-11-24 (`draft/rv-loop-1124`).
The tick also pays for the staging stability rule before any grade, on
every tick of a repository with `staging: [host:]` set. Both loop
repositories on 130.17.17.61 set it (`./.gatehouse.exs:185` here, line 41
of RESHER's), and the watch ticks every 60 s (`interval: 60`,
`packages/lagrange_loop/lib/lagrange/loop/config.ex:123`).

- `Staging.tick/4` runs `stable/5` first
  (`packages/lagrange_loop/lib/lagrange/loop/staging.ex:79`). It reads
  every event of the repository in `reverting/1`
  (`packages/lagrange_loop/lib/lagrange/loop/staging.ex:231`) and again
  in `quiet/4` (`packages/lagrange_loop/lib/lagrange/loop/staging.ex:267`),
  through the unfiltered `events/1`
  (`packages/lagrange_loop/lib/lagrange/loop/staging.ex:456`), and keeps
  the few kinds it needs in Elixir. `landing/1`
  (`packages/lagrange_loop/lib/lagrange/loop/staging.ex:235`) reads the
  live loops and then the events of each, one query per loop.
- `backoff/3` (`packages/lagrange_loop/lib/lagrange/loop/staging.ex:385`)
  and `landed/3` (`packages/lagrange_loop/lib/lagrange/loop/staging.ex:561`)
  read every event again on the grade and deploy paths.
- Store size, read as dev1 in a `READ ONLY` transaction of
  `lagrange_loop_dev1`: 14241 events for `/home/dev1/loops/lagrange`
  (10 MB of `data`, 1 `landed`), 4732 for `/home/dev1/loops/resher`
  (2.9 MB, 0 `landed`); 176 loop rows with no outcome or `running` or
  `waiting`, which `landing/1` reads one by one when they are live.
- So a tick of the Lagrange watch that is not held loads 14241 event
  rows (10 MB of JSON) in `reverting/1`, and up to twice that when a new
  head reaches `quiet/4`, to find a handful of `revert_*` and `landed` rows, plus
  one query per live loop.

What this change could add, for its design: read `revert_started`,
`revert_landed`, `landed` and `staging_not_graded` with a kind filter in
the query (the `:in_repo` read already takes `Ash.Query.filter`, as
`packages/lagrange_loop/lib/lagrange/loop/watch.ex:275` does), and the
live loops' `archived` and `landed` events in one query.
