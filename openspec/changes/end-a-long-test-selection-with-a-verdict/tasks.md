## 1. Passes that survive

- [ ] 1.1 Record a finished file's times and whole-file skip with its pass, and count its modules from the syntax tree; verify `testing/FR-2045/S4` and `S5`; oracle: counting `defmodule` lines by a regular expression holds the pass of S5 back. {tier: deep}
- [ ] 1.2 Keep the recorded time of a merged pass, from a directory and over ssh; verify `testing/FR-2079/S4`; oracle: recording the merged pass now leaves it after the prune. {tier: deep}

## 2. A selection longer than the wall

- [ ] 2.1 Say before the start that the plan is longer than the time left, cut it into parts by the predicted times and run each on a seat with room; verify `testing/FR-12281/S1` to `S4`; oracle: dropping the time left from the comparison starts S1's run with no line. {tier: deep}
- [ ] 2.2 Give a run kept on its host the other seats for parts alone, where the host's row allows it; verify `testing/FR-1437/S3`; oracle: reading `GATEHOUSE_LOCAL_ONLY` alone gives a part no seat. {tier: deep}

## 3. Hosts

- [ ] 3.1 Set the two variables in the gate rows of both check hosts, `person/001-let-the-hosts-share-passes-and-parts.md`; verify one gate on each host prints `shared passes: N merged`; {no-behavior: host configuration}. {tier: mechanical}
