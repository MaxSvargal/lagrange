## Context

See proposal.md, Why. Three tests fail only under host load, in the seed
repeat. The method is the one of
`name-the-load-flakes-and-fix-them-at-their-causes` (design D2 and D3):
reproduce under `mix gatehouse.flake`, confirm the cause with a fault
injection that fails in one run, fix at the cause.

## Decisions

### D1. Wait on a predicate, bound by a ceiling

A fixed window is a guess about speed. Each wait ends when its predicate is
true. A ceiling of 60 s only ends a hung run and is never a pace; a test
that needs the ceiling is red for a real hang.

### D2. `GatesBesideTest` S1 (`testing/FR-1294/S1`)

Cause (reproduced): `assert_receive {:started, "package_repeat", _}, 5_000`
and the `5_000` waits before it. After `send(suites, :release)` the gate
needs the held step's process to end, its capped runner and sampler to
return, the step task to deliver its result and the scheduler to start the
next step. Under a load average of 68 to 120 on 14 cores that chain took
longer than 5 s. The `refute_receive ..., 100` is safe: it only passes more
easily when slow.

Fix: the positive `assert_receive` windows become a shared ceiling of
60 s (D1). The ordering the scenario proves is unchanged: `package_repeat`
does not start before `affected` ends and does start after.

### D3. `first_red_test.exs:77` (`testing/FR-1238/S1`)

Cause (read from the code, to be confirmed): the `late` step sleeps a fixed
1 s, then reads the `step_red` events and writes them to `seen.bin`. The
test asserts exactly one event. The proof of "published when the step ends,
before later steps end" is that the event exists while `late` still runs. A
fixed 1 s stands for "long enough for `early`'s event to be written", which
fails when writing it (a git tree hash, the event file) takes longer than a
second under load, leaving `[]` where `[event]` is asserted.

Fix: `late` runs `after: ["early"]`, so the scheduler starts it only once `early`
is finished and its red recorded (the recording is in `on_result`), and it
reads the events once. No clock and no poll: the test hygiene rules refuse a
deadline loop and a sleep. The proof stays: on the base, where findings print
at the summary, the event is absent when `late` starts.

### D4. `live_admission_test.exs:91` (`testing/FR-1242/S1`)

Cause (read from the code, to be confirmed): `started(250)` collects what
the pool admitted in 250 ms after the idle reading rises. The pool admits on
its 100 ms recheck timer; five lanes then each message the test from their
own process. A delayed timer or scheduler leaves fewer than five inside the
window and the rest fall into the next `started(400) == []`.

Fix: a helper collects admissions until the expected count or the ceiling;
the closing `started(400) == []` stays as the quiescence check that no sixth
lane is admitted.

## Risks

- A ceiling that is too short hides nothing but a hang; 60 s is far above any
  measured step (the longest of these tests runs a few seconds idle).
