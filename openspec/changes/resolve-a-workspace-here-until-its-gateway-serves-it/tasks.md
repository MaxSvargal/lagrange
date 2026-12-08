## 1. Resolution

- [x] 1.1 Record on each gateway `hello` whether its workspace service answers one request (`Links.workspace_service?/1`, `WorkspaceHomes.served?/2`), and resolve a remote home to the gateway only while it does (`WorkspaceHomes.home/1`). {tokens: 60000}
  Verify: `cd packages/lagrange_hosting && mix test test/lagrange/hosting/beam/links_test.exs` green (8 tests), with `pressure_eviction_test.exs`, `workspace_move_test.exs` and `workspace_home_test.exs` green beside it.
  Fault-injection: `packages/lagrange_hosting/lib/lagrange/hosting/beam/workspace_homes.ex`:25 -- drop the `Links.workspace_service?/1` check, as on the base; "resolves to this host while the gateway's workspace service has not answered" went red, reverted, green.
  Caught-by: `packages/lagrange_hosting/test/lagrange/hosting/beam/links_test.exs` -- "a workspace homed on a remote gateway" and "a gateway's workspace service".

## 2. Gates

- [x] 2.1 Run `mix precommit` and `openspec validate resolve-a-workspace-here-until-its-gateway-serves-it --strict`. {no-behavior: gate runs}
  Verify: `mix precommit` green but for this task line's own ledger form, fixed in the same commit; `openspec validate ... --strict` valid.
