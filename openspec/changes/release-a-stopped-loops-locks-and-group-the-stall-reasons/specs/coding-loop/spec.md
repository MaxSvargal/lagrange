## ADDED Requirements

### Requirement: `coding-loop/FR-10008` - a stopped loop's kept claim holds its change and no lock

When the watch's own claim on a change stays held because the change's
newest code loop was stopped (`coding-loop/FR-395`, `coding-loop/FR-397`)
and no live loop runs the change, the watch SHALL, on each tick, refresh
that claim with no locks before it reads the live claims. The change
itself SHALL still wait on the kept claim until it is released, and
another change whose `path:`, `req:` or contract locks overlap the locks
the claim held SHALL NOT wait on them (`coding-loop/FR-403`). A claim of
a live loop SHALL keep its locks. Before it reads the keys of
`coding-loop/FR-293`, each tick SHALL give back every key whose loop ended
with an outcome other than `waiting`, and record one `key_given_back` event
naming the change and the loop.

#### Scenario: a kept claim does not block other changes {#coding-loop/FR-10008/S1}
- **GIVEN** approved changes C, with a task naming `lib/c.ex`, and D, with a task naming `lib/d.ex`, C's newest code loop stopped and the watch's claim on C held with the lock `path:lib`
- **WHEN** the watch ticks
- **THEN** D starts, C waits on the kept claim naming `release --force C`, and C's claim holds no lock

#### Scenario: an ended loop's key is given back {#coding-loop/FR-10008/S2}
- **GIVEN** approved change C and a key on C whose loop ended `refused`
- **WHEN** the watch ticks
- **THEN** C starts, the key is gone and one `key_given_back` event names C and that loop

### Requirement: `coding-loop/FR-10009` - the stall warning names why the waiting changes wait

The `warning:` line the watch writes when it opens a `stall` item
(`coding-loop/FR-272`) SHALL be followed by one line per reason the
waiting changes wait, most changes first and then by reason, at most 10:
the number of changes, the reason, and the first three changes with the
number of the others. A change that waits with no reason SHALL count
under `no reason recorded`. When more than 10 reasons stand, a last line
SHALL give the number of the others.

#### Scenario: twelve reasons over eighteen changes {#coding-loop/FR-10009/S1}
- **GIVEN** 18 waiting changes: 5 on one path lock, 2 on no free slot, 1 with no reason and 10 with a reason each, and a tick stalled past `stall_minutes`
- **WHEN** the watch opens the `stall` item
- **THEN** the warning names 18 changes, its next lines read `5 waiting on the path lock of lib: lock-1, lock-2, lock-3 and 2 more` and `2 no free slot: slot-1, slot-2`, it holds 10 reason lines with `1 no reason recorded: bare`, and its last line reads `and 3 more reasons`
