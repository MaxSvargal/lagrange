## Context

`retry_failures/5` reads the failed tests from a lane's log and reruns
each alone up to three times; the product's ledger check runs only after
the step, on the names that still fail.

## Decisions

- D1. The callback is optional and read through `call/4`, as `held/2` is.
  Its names are the `file: test name` form the lane log prints.
- D2. Known failures stay in the lane's failed set, so the product's
  ledger still judges them and still names a passed row as stale.

## Evidence

217 check host, Axonn prepush logs (tests-research-1126, axonn report,
finding 1): pin-1124s selected 64 files yet its platform step took
3734.9 s, the last lane tick at 1261 s; 10 of its 13 rerun boots were
tests listed in `ops/baselines/main_failures.tsv` (`canvas_*`,
`front_door`, `workspace`, `the_starter_app_publishes_docker_test` x3,
`visitor_scoping_docker`, `storefront_journey_docker`), each failing on
rerun 1 of 3. The same lines appear in hosting-1125d, 1125g and 1125i.
