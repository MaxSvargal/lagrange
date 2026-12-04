## Decisions

- **D1. Forward only what the caller set.** The host's default
  (`PREPUSH_KEEP_GOING`, 0) still applies to every run that does not ask, so
  the overload bound of the stop-at-first-red change holds for lanes and
  routine pushes. A hotfix or a train round asks with `GATEHOUSE_KEEP_GOING=1`.
- **D2. Files ride as arguments, not a bundle.** The bundle already holds the
  tree; the file list is paths in it. `lagrange-lane-gate` rejects a path with
  `..` or a leading `/`.

## Evidence

- 2026-11-23, host 217: the Lagrange train prepush rounds 1123s, 1123t, 1123u,
  1123v, 1123w and 1123x each ran with `GATEHOUSE_KEEP_GOING=1` set locally and
  each stopped at one red (`switches_test`, `claude_plugin_stop_test`,
  `views_test` and others), about 25 minutes per round.
