## Why

The mount compiles each derived suite with the file name `"mounted"`
(`packages/lagrange_test_kit/lib/lagrange_test_kit/mounted.ex:88`). The
recorder keeps a pass only for a test file whose key the run computed
before it started (`packages/gatehouse/lib/gatehouse/tests/recorder.ex:180`),
and `"mounted"` is no such file. So the mounted tests pass and leave no
record:

- The affected check refuses a lane whose named files ran no test of their
  own while mounted tests passed (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:1092`).
  Hotfix laws-1201g went red this way: the observability lane named
  `domain_test.exs`, which ran 0 tests, and the eight mounted matrix tests
  that passed counted as unrecorded.
- The full prepush after laws-1201h went red the same way in
  `lagrange_kernel`. The hotfix that followed sets `LAGRANGE_TEST_KIT_MOUNT=0`
  in each affected lane that names test files (`Gatehouse.Tests.Lanes.recorded/2`),
  so such a lane mounts nothing. Main is green again, but an affected run now
  never runs the derived suites of a domain it touches; only full runs do.

## What Changes

- The mount compiles each module under the package's
  `test/test_helper.exs` and gives the recorder a key for it, computed from
  the domain's resources and the kit's suite sources, so a pass is kept and
  reused like a test file's.
- The affected check counts a pass under the helper as a recorded pass of
  the lane.
- The affected selection runs the mounted suites of a domain when that key
  changed, and the `LAGRANGE_TEST_KIT_MOUNT=0` stopgap goes.

## Consumers

- Lagrange: `packages/lagrange_test_kit/lib/lagrange_test_kit/mounted.ex`,
  `packages/gatehouse/lib/gatehouse/tests/recorder.ex`,
  `packages/gatehouse/lib/gatehouse/tests/lanes.ex`.
- RESHER: none until it mounts the derived suites.

Cost: a key per mounted domain.
Escape hatch: `derived: false` mounts nothing.

## Impact

Test kit and the test gates only. Lanes stop paying for mounted suites that
already passed, and an empty hand file no longer turns a green lane red.
