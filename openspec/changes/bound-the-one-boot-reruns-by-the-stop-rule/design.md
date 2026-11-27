## Evidence

MEASURED 2026-11-25 by the tests-speed lane on dev1, Elixir 1.20.4:

- `--repeat-until-failure 3` ran one passing test four times: the value
  is the number of repeats after the first run.
- With one failing test beside it, a passing test ran once: the flag ends
  the boot at the first round with a failure.
- `--only location:` excludes every test without a listed location, so a
  failed `setup_all` names no located test.

## Decisions

- Each boot takes at least one round, so three boots a partition is the
  most; this is the bound task 2.2 of the base change already measures.
- Parallel reruns under the stop rule would rerun failures that
  `testing/FR-1302/S1` names `not rerun`; keeping them serial there keeps
  the stop rule's report exact, and the one-boot saving still applies.
