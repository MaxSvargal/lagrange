Groups marked *independent* touch disjoint files and can run in parallel after group 1. Groups 7 to 10 wait on the groups they name. One heavy run at a time: only 10.3 and 11.2 run the `cohost` scenario end to end, and the groups before run the local `ansible-playbook` refusal tests and renders. Each role group leaves a regenerated single-product `site.yml` with an empty `git diff` in the demo fixture.

## 1. Allocation

- [x] 1.1 Add `LagrangeHost.Allocation.row/1` and `rows/1` with the formula from `design.md`, refusing a reused or oversized index naming the rows; verify `deployment/FR-228/S1`, `deployment/FR-228/S6`; oracle: `test/host_allocation_test.exs` asserts index 0 and 1 equal the live numbers byte for byte, and both refusals name both rows.
- [x] 1.2 Prove no two allocations collide and no allocation lands on a reserved port, with removal leaving the others fixed; verify `deployment/FR-228/S2`, `deployment/FR-228/S3`, `deployment/FR-094/S2`; oracle: a `stream_data` property over subsets of 0..15 in `test/host_allocation_test.exs`, plus a case that a reserved port inside a slot range fails it.
- [x] 1.3 Move the claim arithmetic of `LagrangeHost.Inventory.port_overlap/2` onto allocated rows and `lagrange_host_reserved_ports`, keeping its name and its property; verify `deployment/FR-206/S5`, `deployment/FR-206/S6`; oracle: the existing property in `test/host_cohost_test.exs` passes over rows from `Allocation.rows/1`, and a reserved port added inside a range refuses naming both claimants.

Group 1 landed this interface for groups 2 to 6 to build on:

- `LagrangeHost.Allocation.rows/1` takes `lagrange_tenants` and returns `{:ok, rows}` ordered by index, each row the tenant row with its numbers added (the private `row/1` holds the formula), or `{:error, text}` for a missing name, a name listed twice, an index outside 0 to 15 (it names every such row) or a reused index (it names both rows). `ports/1` lists every port a row holds.
- `LagrangeHost.Inventory.allocation/2` reads `lagrange_tenants` from the inventory and its `group_vars/all` and returns `Allocation.rows/1`'s result, or `{:ok, []}` when the list is absent. `reserved_ports/0` reads `lagrange_host_reserved_ports` from the platform role's defaults. `port_overlap(rows, reserved)` returns `:ok` or `{:error, "A and B both claim port N"}`. `mix host.converge` runs all three before anything else. 2.2 swaps the source to `allocation.yml` and 9.1 adds the index 0 default row.
- An allocated row uses string keys only. It is the `lagrange_host_allocation` entry in `allocation.yml` and the ledger's tenant row, byte for byte. The declared keys (`domains`, `extensions`, `serving_path`, and `edge` from 4.5) pass through unchanged. The numbers always win over anything the row sets.

```yaml
# group_vars/all/allocation.yml, written by 2.2 under site.yml's header
lagrange_host_allocation:            # a list ordered by index
  - name: reelsberry
    index: 1
    domains: [reelsberry.example, www.reelsberry.example]
    slots:
      a: {port_base: 4200, dist_port: 4570}
      b: {port_base: 4300, dist_port: 4670}
    epmd_port: 4371
    subid_start: 265536
    subid_count: 65536
    db_connections: 22
```

The design and the `FR-228` delta first gave dist ports as `4070 + 200 i`. That misses the live `4370`, so both now read `4370 + 200 i` and `4470 + 200 i`, which spans `4000` to `7470`.

## 2. The declaration and the generated files (*independent* of 3 to 6)

- [x] 2.1 Add `kind` to `LagrangeHost.load/1` (`:product` default, `:host` with no release) and refuse a host declaration with a release or a product declaration setting `lagrange_tenants` and `lagrange_host` together; oracle: `test/host_declaration_test.exs` loads a host fixture and a product fixture and names the conflict.
- [x] 2.2 Make `mix lagrange.host.playbook` write `group_vars/all/allocation.yml` from `Allocation.rows/1` with the same header and staleness check as `site.yml`, and make `mix host.converge` refuse a stale or missing one naming the command; verify `deployment/FR-228/S5`; oracle: `test/host_declaration_test.exs` adds a row, runs the converge task with a stub runner, and reads the refusal.
  Only an inventory that lists `lagrange_tenants` gets `allocation.yml`. A product alone and the owner form write none until 9.1, so the role defaults' rows from `lagrange_products` and `lagrange_host_guests` stand in, and an empty generated list never hides them.
- [x] 2.3 Emit the host play and the tenant play from `Playbook.derive`, selected by `lagrange_tenants`, `lagrange_host` or neither, with the pre-tasks and the ledger post-task on the host play only; verify `deployment/FR-227/S2`; oracle: `--dry-run` from the host fixture plans no release task, from the tenant fixture no machine role, and from the demo fixture both plays.
  Each mixed role has a `host` task file, which the host play imports with `tasks_from: host` and the tenant play leaves out; `alerting` runs in the tenant play only. `test/host_plays_test.exs` resolves the derived plays to their tasks and checks that a product alone keeps every task of the single play it had (`test/fixtures/host_plays/single_play.tsv`), writes each once, and that the host fixture plans no release task. The product's accounts and secrets (`account.yml`, `restore.yml`, `secrets.yml`) run in both plays until 5.3, because `databases`, `backups` and `objects` read them in the host play. A product alone's drift unit is now `<p>-drift` (6.3 names the host's), and the values that follow `lagrange_host_tenant` (the cutover sudoers' caddy reload, the objects stamp suffix) take the tenant's form there. The `escrow`, `names` and `cohost` scenarios are edited for the split but unrun (Molecule).
- [x] 2.4 Add the host repo fixture under `test/fixtures/host` (`ops/host.exs` with `kind: :host`, a two-tenant inventory, generated files) and a tenant fixture that names it; oracle: both load, and `mix host.converge --dry-run` from each prints the plays 2.3 expects.
  The fixtures commit `allocation.yml` alone; `site.yml` and `extensions.yml` are derived into a copy by `test/host_declaration_test.exs`, so a role manifest change in another lane leaves no stale fixture.

## 3. Ledger and tenant pre-task (*independent* of 2, 4, 5, 6)

- [x] 3.1 Rewrite `host_ledger.py`: `lagrange_host_ledger_rows` in host form from `lagrange_host_allocation`, `lagrange_host_refusal` with the tenant branch only, and `lagrange_host_ledger_adopt` from the owner form; verify `deployment/FR-230/S2`, `deployment/FR-231/S1`, `deployment/FR-231/S2`; oracle: refusal and adoption tests in `test/host_cohost_test.exs`, each naming the difference, and adoption of the live owner-form fixture returning the same numbers.
- [x] 3.2 Point `platform/tasks/host_ledger.yml` and `host_ledger_write.yml` at the new filters, with adoption before the write and the write last on the host play; verify `deployment/FR-227/S1`, `deployment/FR-202/S11`; oracle: a local `ansible-playbook` run writes the host form, and a forced failure before the last task leaves the old file.
- [x] 3.3 Make a tenant read its slots, port mapper port and domains from its ledger row into the slot env and the product's `PHX_HOST` default; verify `deployment/FR-230/S1`; oracle: `slot_env` test renders index 1's numbers from a host-form ledger fixture, and `ERL_EPMD_PORT=4371` is present.
- [x] 3.4 Refuse a moved index while the ledger holds a row, naming the tenant and both allocations; verify `deployment/FR-228/S4`; oracle: a refusal test in `test/host_cohost_test.exs`.

## 4. Edge (*independent* of 2, 3, 5, 6)

- [x] 4.1 Add `platform/templates/tenant-site.caddy.j2` with the literal values from `design.md` and `serving_path` per row, and turn `caddy_sites.yml` into a template loop over `lagrange_host_allocation` followed by `caddy validate` before the reload handler; verify `deployment/FR-229/S1`, `deployment/FR-229/S2`; oracle: `test/host_edge_test.exs` renders index 1 with two domains and asserts every literal, and a render whose domain is invalid fails the local validate before any reload task.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/tasks/caddy_sites.yml -- `lagrange_caddy_imports`' owner branch set to `[]`, so an owner's converge writes its Caddyfile without its guest's import, as this change did before
  Caught-by: packages/lagrange_host/test/host_edge_test.exs:207 -- "an owner's converge keeps importing its guest's site, and refuses a guest with none"
- [x] 4.2 Render `caddy.env.j2`'s ask upstream and `LAGRANGE_ASK_ENDPOINT` from the row whose `extensions` names `lagrange_hosting`, and nothing when none does; verify `deployment/FR-229/S3`; oracle: two renders in `test/host_edge_test.exs`.
- [x] 4.3 Delete `lagrange_caddy_served`, `caddy_site` handling and the slot table read in `caddy.env.j2`; oracle: `git grep -n 'caddy_site\|lagrange_default_slot_table\|lagrange_caddy_served' packages/` prints nothing.
  The three deletions are done: `git grep -nwE 'caddy_site|lagrange_caddy_served' packages/` prints nothing, and `caddy.env.j2` reads no slot table. The literal oracle cannot print nothing: `caddy_site` also matches `lagrange_caddy_sites` and `lagrange_caddy_site_files`, and `lagrange_default_slot_table` stays in the owner form's row defaults, `lagrange_slot_table`, the `names` scenario, tests and the old-name upgraders, which 7.1 to 7.3 own and 7.2's oracle greps.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/platform/templates/caddy.env.j2 -- a `LAGRANGE_PLATFORM_UPSTREAM` line read from `lagrange_default_slot_table` appended, as the owner form rendered it
  Caught-by: packages/lagrange_host/test/host_edge_test.exs:291 -- "the hosting tenant's part renders the ask endpoint into caddy.env"

Tasks 4.4 to 4.11 fold the extensions' edge parts in from `design.md`. They wait on 2.2 for the playbook and on 3.2 for the ledger row, and 4.5 to 4.7 replace what 4.1 and 4.2 render.

- [x] 4.4 Read an `edge` key from each `roles.exs` (`site`, `handle`, `env`, `settings`, `required`, `exclusive`, `catch_all`, `runtime_routes`, `globals`, `contract`), refusing `catch_all` or `runtime_routes` without `exclusive`; verify `deployment/FR-237/S4`; oracle: `test/host_declaration_test.exs` loads a manifest with each field and names the extension on the refusal.
- [x] 4.5 Make `mix lagrange.host.playbook` and `mix host.converge` refuse a row's `edge` setting outside its type, an undeclared setting or row key, a missing required setting, a second row on an exclusive part and a tenant name with `-`, naming the rows and the key; verify `deployment/FR-236/S2`, `deployment/FR-236/S3`, `deployment/FR-236/S6`, `deployment/FR-237/S6`; oracle: refusal tests in `test/host_declaration_test.exs` and `test/host_allocation_test.exs`, each writing nothing.
- [x] 4.6 Move `/store/*` out of `tenant-site.caddy.j2` into a `lagrange_storage` role manifest holding only its edge handle, and include each named part's handle in the row's site; verify `deployment/FR-229/S1`, `deployment/FR-236/S5`; oracle: `test/host_edge_test.exs` renders `shop` with and without `lagrange_storage` and asserts the PUT-only route in the first only.
- [x] 4.7 Add `lagrange_hosting`'s edge part from Axonn's live Caddyfile (ask site, catch-all, frame, gallery, admin, assets and platform handles, env) and move the hosting lines out of `platform/templates/caddy.env.j2`, rendering the catch-all row with no site of its own and its file as the last import; verify `deployment/FR-229/S3`, `deployment/FR-236/S1`, `deployment/FR-236/S4`; oracle: `test/host_edge_test.exs` renders `demo` with `base_domain` and asserts every literal and the import order; the `caddy adapt` diff waits for 11.2.
  Fault-injection: packages/lagrange_hosting/priv/ansible/edge/sandboxes.caddy.j2 -- the lifetime branch's guard set to `{% if false %}`, the issuer rendered without the options Axonn's dev Caddyfile passes
  Caught-by: packages/lagrange_host/test/host_edge_test.exs:354 -- "the hosting part carries the issuer's lifetime a row sets into the catch-all"
- [x] 4.8 Adapt the machine `Caddyfile` alone before any site lands, refusing one with a site or route and one missing a part's `globals`, and add each part's contract ports to `port_overlap/2`'s claims; verify `deployment/FR-236/S6`; oracle: two refusal renders in `test/host_edge_test.exs` and a `port_overlap/2` case for `4009`.
- [x] 4.9 Write each part's `contract` into the holder's ledger row, and refuse a tenant whose pin declares another, naming the extension and the field; verify `deployment/FR-236/S7`; oracle: a refusal test in `test/host_cohost_test.exs` from a host-form ledger fixture.
- [x] 4.10 Make `CaddyClient`'s `@id` prefix the product's name and `-` instead of `axonn-`, and grant the `caddy` group to the runtime-routes row's release account only; verify `deployment/FR-237/S1`, `deployment/FR-237/S5`; oracle: a `stream_data` property in `lagrange_hosting`'s `caddy_route_set_test.exs` that `place/3` keeps every route and error route outside the prefix in content and order, and a two-tenant render in `test/host_cohost_test.exs` naming one group member.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/edge.ex -- `if writer,` to `if writer && false,` in namespace/4, so a release named apart from the product's routes prefix writes its playbook
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/host_playbook_test.exs:279 -- "a release whose name is not the product's writes nothing, naming both"
- [x] 4.11 Add the edge read-back to the host's drift, comparing the live configuration less each declared namespace with `caddy adapt` of `/etc/caddy`; verify `deployment/FR-237/S2`, `deployment/FR-237/S3`; oracle: `test/host_edge_drift_test.exs` over JSON fixtures with and without a write outside the namespace; the live run waits for 10.2.

## 5. Tenant provisioning from allocated rows (*independent* of 2, 3, 4, 6)

- [ ] 5.1 Rename `accounts/tasks/guest_accounts.yml` to `tenant_accounts.yml` and `confinement/tasks/guests.yml` to `tenants.yml`, looping over `lagrange_host_allocation` for accounts, `/etc/subuid` and `/etc/subgid` lines, slice and OOM drop-ins; verify `deployment/FR-202/S1`; oracle: a local run on the two-tenant fixture creates both accounts and both subordinate id lines before any tenant play, and a second run reports no change.
  Renamed and looping over `lagrange_host_other_tenants`, the allocated rows less the inventory's own products; `test/host_tenant_provisioning_test.exs` runs both loops (accounts stubbed, ids in check mode). The root run and its second run wait for the `cohost` scenario (10.x).
- [x] 5.2 Make `firewall/templates/nftables.conf.j2` group rows from `lagrange_host_allocation`; verify `deployment/FR-206/S3`; oracle: a two-tenant render holds one rule per port mapper port and one dist rule per tenant, and the single-product render is byte for byte as before.
- [ ] 5.3 Move the machine secrets to the host play with adoption from `lagrange_host_adopts_from`; verify `deployment/FR-231/S3`; oracle: a local run with a seeded `/etc/demo/secrets` copies each name, generates none, and a second run reports no change. {tier: standard}
  Open: the target is the host play from 2.3 (group 2's), and the move edits the `objects`, `backups`, `escrow` and pooler roles that 6.1 also edits; the oracle needs a root run.

## 6. Gate rename across the roles (*independent* of 2 to 5; one commit per role)

- [x] 6.1 Replace `lagrange_host_guest` with `lagrange_host_tenant` in `roles.exs`, the extension manifests and every `when:` across `platform`, `accounts`, `toolchain`, `confinement`, `firewall`, `drift`, `backups`, `objects`, `escrow`, `access`, `base`, and the `media_programs` and `agent_cli` roles of `lagrange_model_access`; oracle: `role_scope_test.exs` passes with the new name, and `git grep -n lagrange_host_guest packages/` prints nothing.
  `git grep -nw lagrange_host_guest packages/` prints nothing; the plain grep still matches `lagrange_host_guests` until 7.2. The default is `lagrange_host is defined or lagrange_host_owner is defined`, which each play's own `lagrange_host_tenant` overrides.
- [ ] 6.2 Make `lagrange_toolchain_as`, `lagrange_status_reader` and `lagrange_drift_unit` the host's `lagrange-*` in the host play and `<p>-*` in the tenant play always; verify `deployment/FR-209/S7`; oracle: `lagrange_as_test.exs` and `lagrange_status_test.exs` render both, and the demo fixture's single-product converge writes both sets.
  Open: the three names follow `lagrange_host_tenant` since 6.1, so each play picks its own; the oracle's converge needs Molecule. The host play's `axonn-as` and `axonn-status` old-name links would collide with an Axonn tenant's `<p>-as` and `<p>-status`.
- [ ] 6.3 Point the host's drift at `/opt/lagrange/build/ops/ansible/site.yml`, synchronized by the host play's last role, and keep a tenant's at its own tree; verify `deployment/FR-227/S3`; oracle: the rendered host unit names the host tree, and the tenant unit is byte for byte as the guest's was.
  Open: no task yet syncs the host tree to `/opt/lagrange/build`, and pointing the unit there first would leave `lagrange-drift` skipped by its `ConditionPathExists`; the sync belongs to the host play's last role and needs a root run to verify.

## 7. Delete the old form (after 2 to 6)

- [ ] 7.1 Add `lagrange_host_owner`, `lagrange_host_guests`, `lagrange_host_guest`, `lagrange_host_cohosted`, `lagrange_default_slot_table` and the row keys `slots`, `epmd_port`, `subid_start`, `caddy_site`, and `lagrange_caddy_src` in a tenant's inventory, to `base/tasks/old_names.yml` with the line to write instead; verify `deployment/FR-230/S5`, `deployment/FR-236/S6`; oracle: `old_names_test.exs` refuses each by name before any change.
- [ ] 7.2 Delete `implied_product/2`, `lagrange_host_products`, `lagrange_product_slices` from guests, `lagrange_slot_table`, `lagrange_hardening_dropins`' guest branch and the owner path of `foreign_products.yml`; oracle: `git grep -nE 'lagrange_host_(owner|guests|guest|cohosted)|lagrange_default_slot_table|implied_product' packages/ openspec/specs/` prints nothing, and `mix precommit`'s dead-names check passes.
- [ ] 7.3 Move the `cohost` scenario's `owner.yml` and `guest.yml` to `host.yml` and two tenant var files, and the `products` and `names` scenarios to allocated rows; oracle: each scenario's vars load through the new filters, and the `names` scenario no longer sets a slot table.
  - Open: the `cohost` vars are in the host form: `owner.yml` and `owner_next.yml` hold demo's, shop's and next's allocated rows and write the host-form ledger, and `guest.yml` and `guest_next.yml` name `lagrange_host`. `test/host_cohost_test.exs` checks the rows against `Allocation.rows/1` and runs the guests' pre-tasks on the ledger the owner writes. Demo still converges as owner and tenant together, not from a separate `host.yml` (10.1), and the scenario's nodes serve slot a only. The `products` edge has rows, but its firewall and releases still read `lagrange_products` (9.2), and `names` still sets a slot table.

## 8. Upgrader (*independent* of 7; after 2)

- [ ] 8.1 Add `mix lagrange_host.upgrade <old> <new> --yes`, keyed to this change's ref, that removes the owner and guest variables, rows' machine keys, the slot table, the guest site file and the moved secret names from a product's inventory, and fails naming the `lagrange_host:` line, file and line number to add; verify `deployment/FR-231/S4`; oracle: `test/lagrange_host_upgrade_test.exs` runs it on an owner fixture and on a guest fixture copied from the live shapes and diffs the result.
- [ ] 8.2 Register it with `mix lagrange.upgrade` so a product's pin bump runs it; oracle: `lagrange.upgrade` from the guest fixture across the ref invokes it, as `lagrange_storage.upgrade` is invoked.

## 9. The product alone (after 2, 3, 6)

- [ ] 9.1 Make an inventory setting neither variable resolve one tenant row at index 0 and run both plays from one repo; verify `deployment/FR-230/S4`, `deployment/FR-094/S1`; oracle: the demo fixture converges in the `default` scenario with index 0's ports, the ledger has one row, and a second converge reports no change.
- [ ] 9.2 Re-run `host_products_test.exs` and the `products` scenario against allocated rows; verify `deployment/FR-094/S3` to `deployment/FR-094/S8`; oracle: the scenario passes with no slot table in its vars. {tier: standard}

## 10. Host and tenants end to end (after 3 to 9)

- [ ] 10.1 Rewrite `molecule/cohost/converge.yml` as host, then `demo` as tenant, then `shop` as tenant, from three trees at two pins, with the owner probe, the snapshot and the process id capture from the existing scenario; verify `deployment/FR-227/S1`, `deployment/FR-227/S4`, `deployment/FR-202/S2`, `deployment/FR-209/S1`, `deployment/FR-209/S2`; oracle: the scenario passes, and a forced Caddy restart turns the probe red once.
- [ ] 10.2 Add the edge, port mapper and lock steps to the scenario; verify `deployment/FR-229/S4`, `deployment/FR-203/S1` to `deployment/FR-203/S5`, `deployment/FR-206/S1`, `deployment/FR-206/S2`, `deployment/FR-206/S4`, `deployment/FR-206/S7`, `deployment/FR-206/S8`, `deployment/FR-202/S12` to `deployment/FR-202/S15`, `deployment/FR-209/S3`, `deployment/FR-209/S5`, `deployment/FR-230/S3`; oracle: each step's assertion from the existing scenario, re-pointed at the tenant play.
- [ ] 10.3 Run the full `cohost` scenario once; oracle: `test/host_cohost_molecule_test.exs` passes.
- [x] 10.4 Pin the aarch64 Garage build beside the x86_64 one as `LAGRANGE_GARAGE_SHA256_AARCH64` in `services.env`, written by `mix services.outdated` and read by `molecule/cohost/vars/host.yml` in place of its literal, and covered by `Ops.Gates.SourceRules.ServicePins`; verify `deployment/FR-053`; oracle: `test/services_outdated_test.exs` prints both checksum lines, and `ops/test/gates/service_pins_test.exs` refuses a file writing the aarch64 checksum.

## 11. Migration rehearsal (after 10)

- [ ] 11.1 Add a `migrate` step to the scenario that converges owner and guest at the previous pin, then the host repo with `lagrange_host_adopts_from`, then each as a tenant at this pin; verify `deployment/FR-231/S1`, `deployment/FR-231/S3`, `deployment/FR-231/S5`; oracle: the ledger is host form with the same numbers, slot env files are byte for byte as before, and every captured process id is unchanged.
- [ ] 11.2 Run the `migrate` step once and record the `caddy adapt` diff of the rendered sites against the step's hand-written ones; oracle: the diff is empty up to the health path, or the template change that closes it is in this change.
- [ ] 11.3 Write the runbook for `130.17.18.224` as `design.md`'s Migration Plan with the real names and the check for each step, under `docs/host-migration.md`; oracle: each step names its check command and its way back.

## 12. Final run

- [ ] 12.1 `MIX_ENV=test mix openspec.check`, `mix precommit`, and one full `mix test` on the final head; oracle: all three pass and the spec bytes ceiling warning is no larger than before this change.
