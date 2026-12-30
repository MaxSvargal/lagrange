## 1. Passes that survive

- [x] 1.1 Record a finished file's times and whole-file skip with its pass, and count its modules from the syntax tree; verify `testing/FR-2045/S4` and `S5`; oracle: counting `defmodule` lines by a regular expression holds the pass of S5 back. {tier: deep}
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/recorder.ex:195 -- the modules counted by a regular expression over the source
  Caught-by: packages/gatehouse/test/gatehouse/tests/recorder_incremental_test.exs:115 -- the pass of a file with `defmodule` in a string is held back
- [x] 1.2 Keep the recorded time of a merged pass, from a directory and over ssh; verify `testing/FR-2079/S4`; oracle: recording the merged pass now leaves it after the prune. {tier: deep}
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/store.ex:318 -- a merged pass stamped with the present time
  Caught-by: packages/gatehouse/test/gatehouse/tests/shared_passes_test.exs:81 -- the pass outlives the prune

## 2. A selection longer than the wall

- [x] 2.1 Say before the start that the plan is longer than the time left, cut it into parts by the predicted times and run each on a seat with room; verify `testing/FR-12281/S1` to `S4`; oracle: dropping the time left from the comparison starts S1's run with no line. {tier: deep}
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/parts.ex:32 -- the plan compared with a thousand times the time left
  Caught-by: packages/gatehouse/test/gatehouse/tests/parts_test.exs:82 -- the run starts with no line and no part
- [x] 2.2 Give a run kept on its host the other seats for parts alone, where the host's row allows it; verify `testing/FR-1437/S3`; oracle: reading `GATEHOUSE_LOCAL_ONLY` alone gives a part no seat. {tier: deep}
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:56 -- `GATEHOUSE_PARTS` never read
  Caught-by: packages/gatehouse/test/gatehouse/tests/parts_test.exs:170 -- a part gets no seat

## 3. Hosts

- [ ] 3.1 Set the two variables in the gate rows of both check hosts, `person/001-let-the-hosts-share-passes-and-parts.md`; verify one gate on each host prints `shared passes: N merged`; {no-behavior: host configuration}. {tier: mechanical}
