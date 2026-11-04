# lagrange_host usage rules

A product's production host, run from the product's own data: neutral
Ansible roles, release scripts and the `host.*` Mix tasks.

- Describe the host in the product's `ops/host.exs`; `LagrangeHost` reads it
  and builds the `ansible-playbook` command, the product's roles first, so a
  product role shadows a package role of the same name.
- Converge with `mix host.converge`, `--check` first. Deploy, roll back,
  read logs and status with `mix host.deploy`, `host.rollback`, `host.logs`
  and `host.status`. Switch the sandbox gateway to the deployed build with
  `mix host.gateway`; read the serving account's sandbox capabilities with
  `mix host.probe --capabilities`. A product keeps no script of its own for
  either.
- Rehearse a change in containers with `mix host.rehearse` and the Molecule
  scenarios under `priv/ansible/molecule` before it reaches a real host.
- Run `mix services.outdated` on a schedule: it fails naming each `LAGRANGE_*`
  pin in `services.env` behind a newer patch and prints the lines to paste.
- A package role names no product: no product name, no path under `apps/`,
  no tenant concept. Put product-specific steps in the product's own roles.
- The library reads no application environment.
