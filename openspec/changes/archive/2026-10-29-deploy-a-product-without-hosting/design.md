## Context

Reelsberry's archived `deploy-to-a-host` lists the gaps it worked around:
group_vars that redefine `axonn_accounts` and `axonn_service_accounts`, an
env template with hosting's three maintenance lines, an empty
`axonn_operator_secrets_fatal`, and a hand-made `prod.exs` API client.

## Decisions

- **Extension vars, not a hosting flag.** A manifest's `vars:` map lands
  in the generated `extensions.yml`. The kernel defaults each gate to off
  (an empty list or string) and never names hosting; hosting's manifest
  turns them on. Playbook group_vars outrank inventory group_vars, so only
  extension facts go there, never a default a product overrides.
- **Account defaults in each consuming role.** Included roles keep their
  defaults private, so `axonn_accounts` is defaulted where it is read, the
  way `lagrange_product` already is.
- **Hosting is detected on the host by its unit.** `release.sh` probes a
  sandbox only when `axonn-probe@.service` exists, which only hosting's
  `builder_platform` installs.
- **The deploy script is a package script.** A generated copy in the
  product would overwrite axonn's own. On the host the script is read from
  the build checkout's `deps/lagrange` after `mix deps.get`.
- **Docker picks the rehearsal port.** `-p 127.0.0.1::22`, then
  `docker port`, so no port is guessed.

## Reuse record

- `accounts/tasks/account.yml` for the new accounts.
- `deploy-lock.sh`, `accounts.sh`, `lagrange-as`, `release.sh`.
- `LagrangeHost.Molecule` for the kernel-only scenario.

## Enforcement

- The kernel-only molecule scenario (S1), the playbook tests (S2), the
  `host.deploy` dry-run test (S3), the molecule runner test (S4), the
  backups container test (S5).

## Risks / Trade-offs

- **axonn's `runtime` role also writes `accounts.env`.** The header line
  differs, so the two writers would flip it. Mitigation: axonn drops its
  task when it takes this pin (listed as a breaking change).
