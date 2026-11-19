## Why

Deploying the loop to a fresh host, 217.194.148.240 (Ubuntu 24.04, root only), on 2026-11-19 needed three hand steps that a converge did not do (MEASURED on that host):

- `packages/lagrange_host/priv/bin/bootstrap.sh:49` refused a host repository without a release and product.env, so the owner account a loop host's inventory names had to be made by hand before `mix host.converge` could log in.
- Every mirror under `/srv/git` was created empty; the converge only warned and named a `git push` for a person to run, and no checkout was made until then.
- Nothing installed the agent CLI the loop turns run; on the dev server it was put in `~dev1/.local/bin/claude` by hand.
- Axonn and Reelsberry declare no `lagrange_loop`, so `mix lagrange.loop setup` does not exist in their checkouts; `mix lagrange_gen.install` never added it.

The sign-in of that CLI stays a person step: it is a credential.

## Evidence

- 2026-11-19, 217.194.148.240: the first `mix host.converge` from a fresh host repository left `/srv/git/{lagrange,axonn,reelsberry}.git` empty, warned in `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/mirrors.yml`, and `mix host.probe --loop` failed `loop:agent-cli:loop`.
- `packages/lagrange_host/priv/bin/bootstrap.sh` exits on a host repository without `ops/host/product.env`.
- In the Reelsberry and Axonn clones, `mix lagrange.loop setup` printed "The task lagrange.loop could not be found"; `packages/lagrange_gen/lib/mix/tasks/lagrange_gen.install.ex` adds only `gatehouse` and `gatehouse_openspec`.

## What Changes

- `bootstrap.sh` takes a host repository whose `ops/host.exs` is `kind: :loop_host`: the admin account is the inventory's `ansible_user`, no release is needed, and after the account is proven it runs `mix host.converge` from the workstation instead of shipping a playbook.
- A loop repository row takes `seed` (a checkout on the workstation, relative to the host repository) and `seed_ref` (default the row's branch). An empty mirror is pushed that ref as its branch from the workstation, through `sudo -n lagrange-as -n <mirror owner> git-receive-pack`; a mirror holding a branch is never pushed.
- The loop owner gets the agent CLI at `lagrange_loop_agent_cli_version` in `~/.local/bin` when it has none; an installed one is left alone.
- `mix lagrange_gen.install` adds `lagrange_loop` beside `gatehouse` and `gatehouse_openspec`.

## Non-Goals

- Signing the agent CLI in, or carrying a credential to the host.
- Updating an installed agent CLI (it updates itself).
- Seeding a mirror that already holds a branch, or forcing a ref.

## Impact

- `packages/lagrange_host`: `priv/bin/bootstrap.sh`, `priv/ansible/roles/loop_host/tasks/mirrors.yml`, `tasks/account.yml`, `defaults/main.yml`, `test/bootstrap_test.exs`, `test/loop_host_mirrors_test.exs`, new `test/loop_agent_cli_test.exs`.
- Capability: `loop-host` (ids in `deployment`).

## Consumers

- A person standing up a loop host: `bootstrap.sh <ip>` on a root-only host ends with a converged loop host, short of the CLI sign-in.
  Cost: the workstation needs the seed checkouts at the paths the rows name.
  Escape hatch: a row without `seed` keeps the warning and the hand push.
