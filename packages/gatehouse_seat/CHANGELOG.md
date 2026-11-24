# Changelog

## Unreleased

- `Gatehouse.Seat` admits gate runs through one machine-wide seat with a
  CPU and a memory capacity, one run per worktree, and a log path per run
  (`gates/FR-056`). `Gatehouse.Seat.Peak` records one memory peak per run.
- `mix gatehouse.door <rung> [--kind heavy|gate|light]` takes the rung's
  share before the alias's next command compiles, from the installed
  archive and the `seat` object of `<git common dir>/gatehouse/config.json`
  (`gates/FR-058`). Without the archive, or with one at another version
  than the project's `gatehouse_seat` dependency, it warns once naming
  `mise install` and the run goes on unseated.
- Every waiter of the seat waits in one list in arrival order, and a waiter
  past `starve_after_s` (600 s) holds back later ones that would fit
  (`gates/FR-057`). `Gatehouse.Seat.Records.join/3`, `first?/2` and
  `leave/2` list a waiter for a seat outside this one's capacity, ordered
  among the waiters of its scope; `Gatehouse.Seat.status/1` names each
  waiter's place, share, the holders it waits on and what it is short of.
  `Gatehouse.Seat.Settings.read/1` reads the `seat` object of
  `<git common dir>/gatehouse/config.json`.
- `mix gatehouse.door <rung> --kind heavy` (or a rung the settings'
  `rungs` map names `heavy`) enqueues `mix <rung>` with `mix
  gatehouse.heavy`, waits on the ticket and ends the alias with the run's
  exit status; a `SIGTERM` ends the wait with exit 143 and leaves the
  ticket queued for `mix gatehouse.heavy wait ID` (`gates/FR-059`).
