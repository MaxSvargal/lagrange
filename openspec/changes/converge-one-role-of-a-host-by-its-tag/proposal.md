## Why

On 217.194.148.240 root login and password login stayed open after its
converge: the `access` role hardens sshd only with
`lagrange_admin_verified=true`
(`packages/lagrange_host/priv/ansible/roles/access/tasks/sshd.yml:7`), which
only `bootstrap.sh` passed.
`deployment/FR-472` (change `run-loop-checks-on-a-check-host`) now passes
it on a loop host converge as a non-root key login. Closing sshd on a host
that is already converged, or changing one sshd value later, should then
cost the `access` role alone. A full loop host converge took about 20
minutes on 217 (2026-11-20, the orchestrator's run).

`mix host.converge` (`packages/lagrange_host/lib/mix/tasks/host.converge.ex`)
already hands any argument it does not know to `ansible-playbook`, so `mix host.converge --host NAME --tags access` runs
today. Nothing states it, its dry run does not say which roles it selects,
and nothing proves that the loop play under `--tags access` reaches the
`sshd` tasks and only the `access` role: a role whose tasks come in through
a dynamic include without `apply: tags:` is skipped under a tag
(`carry-a-roles-tags-into-its-included-tasks`), and the next role to gain
one would make a tag-scoped converge a silent no-op.

## What Changes

- **A converge of one role by its tag (`deployment/FR-477`).**
  `mix host.converge --tags TAGS` hands `--tags TAGS` to the play with the
  flags the converge adds itself (`deployment/FR-472`), and its dry run
  names the roles the tags select. A local listing of the generated loop
  play under `--tags access` holds the `access` role's sshd tasks and no
  task of another role but the `always` ones.

## Non-Goals

- Tagging the includes of other roles: `carry-a-roles-tags-into-its-included-tasks`.
- Skipping the loop probe after a tag-scoped converge: it reads, it does
  not converge, and it takes seconds.
- Hardening a host other than through the `access` role.

## Impact

- `packages/lagrange_host`: `mix host.converge` (moduledoc, dry-run note);
  one test file.
- Overlaps checked: `converge-a-loop-host-in-one-command` (the loop play
  itself), `harden-the-shared-host` (guest products, no sshd),
  `retire-the-loop-hosts-hand-stopgaps` and
  `check-drift-against-the-tree-it-read` (no tags),
  `pin-products-to-a-stable-release-tag` (product pins). None states a
  tag-scoped converge.
