## Context

Each role was classified by what its tasks name. `git grep -l -i` for
sandbox, bwrap, gateway and tenant gives, per role:

| role | files |
|---|---|
| confinement | 23 |
| gateway | 11 |
| databases | 7 |
| backups | 5 |
| platform | 5 |
| alerting | 3 |
| wireguard | 3 |
| base | 2 |
| firewall | 1 |

In backups, platform and alerting, the matches are watched units and
paths, which are per-product values, not hosting code.

## Decisions

- **Roles follow the package that owns the behaviour.** The ffmpeg install
  goes with model access, because both products run media programs.
- **A generated playbook, not a role dependency graph.** Ansible role
  `dependencies` would rerun shared roles. An ordered list matches what
  `site.yml` does today.
- **`ci` stays with axonn.** It serves axonn's own repository, not a
  product feature.

## Reuse record

- The `lagrange_host` roles, unchanged inside.
- `ops/host.exs`, which already names `release:`.
- `LagrangeHost.Molecule` for the new scenarios.

## Enforcement

- `deployment/FR-095/S1` compares the derived list with axonn's
  `site.yml`.
- Molecule scenarios converge each extension.

## Risks / Trade-offs

- **Role order changes a converge.** Mitigation: S1 requires equality for
  axonn before `site.yml` is replaced.

## Conflict with axonn's `package-the-host-tooling`

That completed change (9 of 9 tasks) placed confinement, gateway and
toolchain in the platform and kept the builder roles in axonn. This change
splits confinement, moves gateway and the builder roles to
`lagrange_hosting`, and keeps toolchain in the kernel. The difference
follows the extension contract, which did not exist then; the completed
change is not edited.
