## 1. Global options (deployment/FR-398)

- [x] 1.1 Write `deployment/FR-398/S1` to `S3` first in `packages/lagrange_host/test/loop_serve_edge_test.exs` (render with the `render.sh` harness of `loop_serve_test.exs`), then add `LagrangeHost.ServeEdge.check_global/1`, call it where `LoopRows.check/1` is called, and extend `templates/serve-Caddyfile.j2` and `defaults/main.yml` (`lagrange_serve_caddy_global: {}`); verify S1 to S3 and `loop_serve_test.exs`; oracle: rendering the block even when the map is empty fails S1.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/serve-Caddyfile.j2 -- the `{% if %}` guard around the global block removed
  Caught-by: packages/lagrange_host/test/loop_serve_edge_test.exs -- "an unset variable renders today's Caddyfile"

## 2. Port guard (deployment/FR-399)

- [x] 2.1 Write `deployment/FR-399/S1` and `S2` first in `test/lagrange_serve_ports_script_test.exs` with a fake `ss` first on `PATH`, then add `files/lagrange-serve-ports`; verify both; oracle: treating every listener as passing fails S1.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-serve-ports -- the process-name comparison replaced by `true`
  Caught-by: packages/lagrange_host/test/lagrange_serve_ports_script_test.exs -- "a port held by another process names the holder"
- [x] 2.2 Write `deployment/FR-399/S3` first (task order read from `tasks/serve.yml`), then install the script, run it before the Caddyfile task with the resolved ports, and add `validate: caddy validate --adapter caddyfile --config %s` to the Caddyfile task; verify S3; oracle: moving the port check after the Caddyfile task fails S3.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/serve.yml -- the port check moved below the Caddyfile task
  Caught-by: packages/lagrange_host/test/loop_serve_edge_test.exs -- "the port check runs before the Caddyfile is written"

## 3. Pruning and static sites (deployment/FR-400, FR-401)

- [x] 3.1 Write `deployment/FR-400/S1` and `S2` first in `test/lagrange_serve_sites_script_test.exs` (a temporary site directory with headed and foreign files), then add `files/lagrange-serve-sites` and replace the find-and-delete tasks in `tasks/serve.yml` with a call to it and a warning that prints each `kept-foreign` line; verify both; oracle: deleting every file not kept fails S1.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-serve-sites -- the first-line header test removed
  Caught-by: packages/lagrange_host/test/lagrange_serve_sites_script_test.exs -- "a hand-made site survives"
- [x] 3.2 Write `deployment/FR-401/S1` and `S2` first in `test/loop_serve_edge_test.exs`, then add `templates/serve-static.caddy.j2`, `LagrangeHost.ServeEdge.check_static/1`, the `lagrange_serve_static_sites` default (`[]`) and the loop in `tasks/serve.yml` (kept in the prune's keep list; `serve.yml` also runs when only static rows exist); verify S1 and S2; oracle: a template that writes `basic_auth` fails S1.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/serve-static.caddy.j2 -- a `basic_auth` block added
  Caught-by: packages/lagrange_host/test/loop_serve_edge_test.exs -- "a static row renders a file server"
- [x] 3.3 Write `deployment/FR-401/S3` first (the adopt tasks read in order and the refusal text), then add the foreign-file check and the `adopt: true` copy to `NAME.caddy.pre-adopt` in `tasks/serve.yml`; verify S3; oracle: writing the row over a headerless file without the copy fails S3.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/serve_static.yml -- the `adopt` condition on the refusal removed
  Caught-by: packages/lagrange_host/test/loop_serve_edge_test.exs -- "a hand-made file is adopted only on request"

## 4. Docs and gates

- [x] 4.1 Extend the Molecule scenario of the loop host: a foreign `*.caddy` file stays after a converge, and a listener on the configured port refuses the converge with the named finding; run it once.
  Verify: `mix test test/host_loop_molecule_test.exs --include integration_docker` in `packages/lagrange_host`, 0 failures.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-serve-sites -- the header test removed
  Caught-by: Molecule verify "a foreign site file stays"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-serve-sites -- the first-line header test removed
  Caught-by: packages/lagrange_host/test/lagrange_serve_sites_script_test.exs -- "a hand-made site survives"
- [x] 4.2 `packages/lagrange_host/usage-rules/hosts.md`: a short section on the global options, the port finding, what pruning keeps and the static site row. {no-behavior: documentation}
- [x] 4.3 Product inventory `/Users/maxsvargal/Documents/Projects/dev-server-host`, `ops/ansible/inventory/group_vars/all/loop.yml`: add `lagrange_serve_caddy_global` with the host's current options (`https_port: 8443`, `auto_https: disable_redirects`, `default_sni` as in `/etc/caddy/Caddyfile` today, `protocols: [h1, h2]`); render the Caddyfile for dev1 and compare it to the live file with no host access (the owner pastes the live file or runs the render check in the product); verify the rendered block equals the live global block. No behaviour change in Lagrange; the check is the comparison. {no-behavior: a product inventory edit}
  Verified 2026-11-15: the Caddyfile rendered from the role template and the product `loop.yml` equals the saved live Caddyfile of dev1 apart from the two comment lines; the inventory edit is left uncommitted in the product.
- [x] 4.4 Run `mix precommit`, `openspec validate serve-the-edge-without-owning-the-host --strict` and `mix gatehouse.openspec.check`. {no-behavior: gate run only}
- [x] 4.5 Person task `person/001-confirm-the-static-site-row.md`: the host owner reads the hand-made static site file on dev1, confirms the row (`name`, `domains`, `root`, `encode`, `header_remove`, `adopt: true`) in the product inventory, and runs the converge. {no-behavior: a decision and a recorded run on a real host} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
- [x] 4.6 Static row names may be domain-style (`scr/001-a-static-site-row-name-cannot-be-a-domain.md`). Write first, in `packages/lagrange_host/test/loop_serve_edge_test.exs` under `deployment/FR-401/S2`: a static row named `wedding-dresses-cheap.com` with `adopt: true` passes `check_static/1` (the one check `LagrangeHost.Inventory.loop_rows/2` (so load) runs on the rows), and the role's file path for it is `{{ lagrange_serve_sites }}/{{ name }}.caddy`; names with `/`, `..`, uppercase, a leading or trailing dot or a leading `-` are refused naming the row and `name`; a serving row's name keeps the account-style rule. Then widen the name rule for static rows only in `LagrangeHost.ServeEdge`; verify with `mix test test/loop_serve_edge_test.exs`. Oracle: accepting any string as a static name fails the refusal test. Verified: `mix test packages/lagrange_host/test/loop_serve_edge_test.exs`, 23 passed.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/serve_edge.ex -- the static name pattern replaced by `\A.+\z`
  Caught-by: packages/lagrange_host/test/loop_serve_edge_test.exs -- "a domain-style static name is accepted and unsafe names are refused"
