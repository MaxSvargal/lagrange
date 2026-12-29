## 1. A lost connection is the seat's (`testing/FR-12200`)

- [x] 1.1 Raise a template build whose error block names a lost connection and no refusal of the server as `DBConnection.ConnectionError`, so the run builds once more (`testing/FR-12200/S1`, `S2`, `S4`). {tokens: 20000} {tier: standard}
  Verify: `mix test test/lagrange_test_kit/database_template_red_test.exs` and `mix test --only integration_docker test/lagrange_test_kit/database_template_lost_test.exs` in `packages/lagrange_test_kit`.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex -- every failed build is a red of the tree, as before
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/database_template_red_test.exs -- "a build that lost its connection raises the connection's error"
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex -- a refusal of the server beside the lost connection is not looked for
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/database_template_red_test.exs -- "a refusal of the server beside a lost connection stays the tree's"
- [x] 1.2 Read that error as an environment fault with no finding in the loop's gate, verdict and blocked notes (`testing/FR-12200/S3`). {tokens: 15000} {tier: standard}
  Verify: `mix test test/lagrange/loop/template_red_test.exs` in `packages/lagrange_loop`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate.ex -- the lost build is not looked for
  Caught-by: packages/lagrange_loop/test/lagrange/loop/template_red_test.exs -- "a template build that lost its database twice is the seat's fault"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/verdict.ex -- the restart line of a build that recovered counts too
  Caught-by: packages/lagrange_loop/test/lagrange/loop/template_red_test.exs -- "a build that recovered leaves the red of the tests theirs"
