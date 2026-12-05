# gatehouse_seat usage rules

The one seat a machine admits gate runs through. A share has a CPU and a
memory part; it is a listening loopback port of the holder's process.

- Build a request with `Gatehouse.Seat.request/3` (rung, kind `:heavy`,
  `:gate` or `:light`, options), then `Gatehouse.Seat.take/2` to wait for a
  share or `Gatehouse.Seat.ask/2` for one try. End the run with
  `Gatehouse.Seat.release/2` and its exit status, so its memory peak lands
  in the ledger at `Gatehouse.Seat.Peak.path/1`.
- `Gatehouse.Seat.held?/1` says whether an ancestor already holds a share;
  a run inside one takes no second share.
- `Gatehouse.Seat.status/1` gives the status lines;
  `Gatehouse.Seat.reservation/2` the memory a rung reserves;
  `Gatehouse.Seat.log_path/2` and `Gatehouse.Seat.run_id/0` a run's log and
  id.
- Do not hold a share by any other means than a held port, and do not
  write the records under `Gatehouse.Seat.dir/1` by hand.
- Add no dependency to this package: it builds as a Mix archive.
- Put `mix gatehouse.door <rung>` first in a gate alias, then the gate's
  own command: `precommit: ["gatehouse.door precommit", "gatehouse.run
  precommit"]`. Install the archive with `mise install` (the `postinstall`
  hook), never by loading gate code from `mix.exs`. (advisory: a product mix.exs is not scanned)
- Read the seat's settings with `Gatehouse.Seat.Settings.read/1`. A run
  that waits for something other than a share (a product's heavy-run
  ports) lists itself with `Gatehouse.Seat.Records.join/3` under its
  scope, tries only while `Gatehouse.Seat.Records.first?/2`, and ends the
  wait with `Gatehouse.Seat.Records.leave/2`.
