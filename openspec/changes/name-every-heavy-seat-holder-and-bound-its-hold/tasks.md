## 1. The bound, on dev1

- [x] 1.1 {no-behavior: a reading; its result edits design.md and docs/agents/measurements.md} On dev1, read only, read the wall time of every `prepush` of the last 7 days from the verdict rows and the prepush logs under `/home/dev1/loops/logs`, green and red apart, and whether any heavy seat record is older than 2 hours now. Record each as `MEASURED <date>` in design.md, Measurements, and in `docs/agents/measurements.md`. Then set `hold_max_minutes` by design.md, Thresholds, in D3, the proposal and `testing/FR-1416`. Verify the record states the longest green run and the bound it gives. {tokens: 15000}
  Verify: design.md, Measurements, states the longest green hold on dev1 (79 min, `953df6ac` and `baf578f0`) and the bound it gives (180); D3, Thresholds, the proposal and `testing/FR-1416` say 180; `docs/agents/measurements.md` holds the record.

## 2. Naming the holder (`testing/FR-1417`, `testing/FR-1414`, `testing/FR-1415`)

- [x] 2.1 Create `packages/gatehouse/test/gatehouse/heavy_seat_holder_test.exs` with a `# protects:` header for `testing/FR-1417`, `testing/FR-1414` and `testing/FR-1415`, using `Gatehouse.HeavyQueueFixture` and a fake holder that takes the seat through `hold/3` in its own OS process. Write `testing/FR-1417/S1` first, red on the base, whose record has no `account`. Then add `account` and `repo` to `Records.write/2` and the waiter line of `testing/FR-935/S2` (design D4). Verify S1 and `heavy_run_test.exs`. Oracle: a `repo` taken from the working directory alone fails S1, which starts in a subdirectory. {tokens: 30000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/heavy_seat_holder_test.exs test/gatehouse/heavy_run_test.exs`, 20 passed; S1 was red on the base, its record without `account`.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/records.ex -- `repo` taken from the working directory alone (`repo: dir`)
  Caught-by: packages/gatehouse/test/gatehouse/heavy_seat_holder_test.exs:96 -- "the record and the waiter name the holder's account and repo"
- [x] 2.2 After 2.1, write `testing/FR-1414/S1` and `S2` first in `heavy_seat_holder_test.exs`, both red on the base, which keeps the old text on `:busy`. Then have `HeavyRun.admit/1` answer `{:busy, port}` and `admit_local/3` mark the holder text of design D1. Update the queue's callers of `:busy`. Verify both scenarios, `heavy_queue_test.exs`, `heavy_order_test.exs`, `heavy_seat_test.exs` and `heavy_aging_test.exs`. Oracle: marking the text only when `waiting` is empty keeps S2's load text and fails S2. {tokens: 40000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/heavy_seat_holder_test.exs test/gatehouse/heavy_run_test.exs test/gatehouse/heavy_queue_test.exs test/gatehouse/heavy_order_test.exs test/gatehouse/heavy_seat_test.exs`, 38 passed; S1 and S2 were red on the base (no `waiting` line; the load text kept). `heavy_aging_test.exs` is not on this base. `admit_local/3` is the one caller of `admit/1`.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/queue.ex -- the holder text marked only when `waiting` is empty
  Caught-by: packages/gatehouse/test/gatehouse/heavy_seat_holder_test.exs:169 -- "a stale load text is replaced by the seat's holder once the load falls"
- [x] 2.3 After 2.2, write `testing/FR-1415/S1` and `S2` first, both red on the base, whose status says `none`. Then add `Records.held/0` and the seat lines of `status/0` (design D2). Verify both scenarios and every status test of `heavy_queue_test.exs`, `heavy_abandon_test.exs` and `heavy_aging_test.exs`. Oracle: a `held/0` that lists only seats with a record misses S2. {tokens: 30000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/heavy_seat_holder_test.exs test/gatehouse/heavy_queue_test.exs test/gatehouse/heavy_wait_test.exs test/gatehouse/heavy_pull_test.exs test/gatehouse/heavy_seat_test.exs test/gatehouse/heavy_run_test.exs test/gatehouse/heavy_order_test.exs`, 50 passed; S1 and S2 were red on the base (`holders:` said `none`). `heavy_abandon_test.exs` and `heavy_aging_test.exs` are not on this base; the status tests of `heavy_wait_test.exs`, `heavy_pull_test.exs` and `heavy_seat_test.exs` stand in. A running ticket's seat is matched to its line by the record's `pid`, the ticket's runner, since a ticket keeps no seat token.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/records.ex -- `held/0` lists only seats whose record names a live holder
  Caught-by: packages/gatehouse/test/gatehouse/heavy_seat_holder_test.exs:213 -- "a seat with no record is still listed"

## 3. The holder's bound (`testing/FR-1416`)

- [ ] 3.1 After 1.1, create `packages/gatehouse/test/gatehouse/heavy_hold_bound_test.exs` with a `# protects:` header for `testing/FR-1416`, and write `S1` to `S3` first, `S1` and `S2` red on the base, where the run holds on. Then add the watchdog of design D3 to `hold/3`, reusing `Queue.Watch` and the tree stop of `testing/FR-1354`, plus `hold_max_minutes` in `packages/gatehouse/usage-rules.md` and `CHANGELOG.md`. Verify S1 to S3, `heavy_run_test.exs`, `heavy_hang_test.exs` and `heavy_signal_test.exs`. Oracle: a watchdog that halts without stopping the children leaves S1's command running and fails S1. {tokens: 50000}

## 4. On dev1

- [ ] 4.1 {person: person/001-read-dev1-seat-holders.md} {no-behavior: graded by the tests of 2.x and 3.x} After this change is on `green`, on dev1, read one `mix gatehouse.heavy status` while a staging prepush holds the seat, and confirm it lists that holder with account and repo. Then confirm a queued ticket behind it names the holder. Record it as `MEASURED <date>` in design.md. {tokens: 5000}

## 5. Gates

- [ ] 5.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate name-every-heavy-seat-holder-and-bound-its-hold --strict`. Verify each exits 0. {tokens: 15000}
