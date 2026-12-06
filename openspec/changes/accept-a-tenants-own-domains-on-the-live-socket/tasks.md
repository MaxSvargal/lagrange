## 1. The host writes the domains

- [x] 1.1 Set `lagrange_slot_domains` from the ledger row in `roles/platform/tasks/host_ledger.yml`, write `LAGRANGE_DOMAINS` in `roles/platform/templates/slot.env.j2`, and add `test/slot_env_domains_test.exs`, rendering as `test/host_edge_test.exs` does. Verify: `cd packages/lagrange_host && mix test test/slot_env_domains_test.exs`. Oracle: `deployment/FR-521/S1` and `S2` pass, and `test/host_edge_test.exs` still passes. {tokens: 20000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/templates/slot.env.j2 -- changed the domains guard `length > 0` to `length > -1`
  Caught-by: packages/lagrange_host/test/slot_env_domains_test.exs -- "a row without domains writes no line"

## 2. The kernel reads them

- [x] 2.1 Add the `LAGRANGE_DOMAINS` row and the first-domain fallback for `url` to `Lagrange.Platform.Kernel.endpoint_rows/0`, with `test/lagrange/product/domains_row_test.exs`. Verify: `cd packages/lagrange_kernel && mix test test/lagrange/product/domains_row_test.exs`, then the playbook agreement test. Oracle: `platform/FR-333/S1` and `S2` pass, and the generated playbook lists `LAGRANGE_DOMAINS`. {tokens: 25000}
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_kernel.ex -- first_domain_url/1 took `List.last(hosts)` instead of the first domain
  Caught-by: packages/lagrange_kernel/test/lagrange/product/domains_row_test.exs -- "the first domain names the endpoint and the list is lower-cased"

## 3. The socket accepts them

- [x] 3.1 Add `LagrangeWebKit.Origin.listed?/2` with `test/lagrange_web_kit/origin_listed_test.exs`, driving `Phoenix.Socket.Transport.check_origin/5`. Verify: `cd packages/lagrange_web_kit && mix test test/lagrange_web_kit/origin_listed_test.exs test/lagrange_web_kit/origin_test.exs`. Oracle: `platform/FR-334/S1` and `S2` pass; with `listed?/2` returning `true` for any origin, S2 fails. {tokens: 25000}
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web_kit/origin.ex -- listed?/2 returned `true` for every origin
  Caught-by: packages/lagrange_web_kit/test/lagrange_web_kit/origin_listed_test.exs -- "an unlisted host, an http origin, an unlisted subdomain and a hostless origin are refused"
- [x] 3.2 Make the endpoint rows write the `check_origin` MFA when `LAGRANGE_DOMAINS` is set and the endpoint sets none, adding the case to `test/lagrange/product/domains_row_test.exs`. Verify: the same kernel test. Oracle: `platform/FR-334/S3` passes, and a product with no `check_origin` gets the MFA. {tokens: 15000}
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/extension.ex -- listed_origin_check/3 stopped skipping an endpoint that sets its own check_origin
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/extension_origin_test.exs -- "a product with no check_origin gets the listed-origin check and one with its own keeps it"
- [x] 3.3 Make `Lagrange.Hosting.Routing.Origin.valid?/1` accept listed domains, with `test/lagrange/hosting/routing/origin_listed_test.exs`. Verify: `cd packages/lagrange_hosting && mix test test/lagrange/hosting/routing/origin_listed_test.exs`. Oracle: `platform/FR-334/S4` passes, and the existing tests that refuse unregistered origins still pass. {tokens: 15000}
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/routing/origin.ex -- listed?/1 stopped matching the listed domains
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/routing/origin_listed_test.exs -- "a listed domain is accepted and an unlisted origin is refused"

## 4. Gates

- [x] 4.1 Run `mix precommit` and fix what it reports. Verify: it exits 0. Oracle: the gate's own report. {no-behavior: gate runs} {tokens: 10000}

## 5. Adoption

- [ ] 5.1 Axonn: bump the pin and converge. Drop `PHX_HOST` from `ops/ansible/templates/axonn.env.j2`, and replace the hand-joined platform origins in `config/runtime.exs` with the rows. Verify: the scoped tests for the routing origin and the env template pass, and `ansible-playbook --check` shows `LAGRANGE_DOMAINS` in both slot files. Oracle: after the restart, a LiveView page on `axonn.io` connects its socket, and an `Origin: https://evil.example` upgrade is refused with 403. {tokens: 40000}
- [ ] 5.2 Reelsberry: bump the pin and drop `PHX_HOST` from `ops/ansible/templates/reelsberry.env.j2`. Verify: its env template test passes, scoped. Oracle: after the converge and restart, a LiveView page on each of `reelsberry.com`, `www.reelsberry.com` and `reelsberry.axonn.io` connects its socket. {tokens: 15000}
