## 1. Membership on every durable path

- [ ] 1.1 Add the finding of D1 to `Lagrange.Outbox.SignalListing`; verify `engine/FR-591/S1` in `packages/lagrange_kernel/test/lagrange/outbox/unchecked_listener_test.exs` with a fixture plain listener; oracle: a finding keyed on the delivery alone also reports a listener built on `Lagrange.Outbox.Listener`, which the test includes and expects silent.
- [ ] 1.2 List the AshOban triggers of `Run.Lifecycle`, `Gate` and `ClientError` with the actor each runs as (D2), and move any that persists a user; verify the listing names each trigger and the property of 1.3 covers it; oracle: a trigger given a stored user in a fixture is listed as acting for a person.
- [ ] 1.3 Write the property `engine/FR-591/S2` over every durable path the listing knows; verify it in `packages/lagrange_engine/test/lagrange/engine/durable_paths_property_test.exs`; oracle: a fixture path that loads its actor without the entry check fails the property on its first non-member.

## 2. Compensation key

- [ ] 2.1 Derive the key of D3, put it on the compensation context and on both result events; verify `engine/FR-592/S1` and `S2` in `packages/lagrange_engine/test/lagrange/engine/flow/compensation_key_test.exs`; oracle: a key that includes the attempt's wall-clock time differs between the two calls of S1.
- [ ] 2.2 Add an upgrade notice naming each product `compensate/2` that does not read `idempotency_key`; verify the step's test with a fixture product; oracle: a notice keyed on the module name alone names a compensation that already reads the key.

## 3. Upstream

- [x] 3.1 (attended, person) Propose to ash_oban that `lookup_actor` receive the job's tenant, so a persister can check membership itself; record the issue link in `Lagrange.Accounts.ActorPersister`'s moduledoc; verify the link resolves; oracle: none. Posted: https://github.com/ash-project/ash_oban/issues/230.
  Draft for the owner to post: `upstream/ash-oban-lookup-actor-gets-no-tenant.md` (title, environment from `mix.lock`, a reproduction that needs no database, expected and actual; checked 2026-11-05: ash_oban 0.10.3 is the latest release and `main` is unchanged). Revisit date of the workaround: `ops/baselines/upstream_workarounds.tsv`, row `Lagrange.Accounts.ActorPersister`, until 2027-02-05.
  Recommended: file the ash_oban issue as written (lookup_actor receives the job's tenant); the local membership check stays until a release carries it.

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix openspec.check` and `openspec validate act-for-members-on-every-durable-job --strict`.
