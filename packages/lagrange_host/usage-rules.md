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
- On the host, `lagrange-as` runs a command as another account (the build
  account for a checkout and its release), and a path the build account does
  not own fails the rehearsal naming it. The rehearsal is `mix
  gatehouse.heavy -- molecule test -s push_deploy`, run by hand and not in
  `precommit` (`deployment/FR-078`). Its data is the sanitized export that
  `<product>-rehearsal-export`, in the `backups` role once
  `lagrange_rehearsal_recipient` is set, leaves as
  `/var/lib/<product>/rehearsal/latest.dump.age` by running the release's
  `rehearsal_export/1` on a scratch restore (the role names the
  product's release module).
- Name the Molecule scenarios a git range changes with `mix host.scenarios
  affected OLD..NEW`. `LagrangeHost.Molecule.reaches/3` is the scenario's role
  map under it, and `LagrangeHost.Molecule.inputs/2` the files a scenario's
  test is keyed over in the tier store (`testing/FR-1005`, `testing/FR-1072`).
- Run `mix services.outdated` on a schedule: it fails naming each `LAGRANGE_*`
  pin in `services.env` behind a newer patch and prints the lines to paste.
- A package role names no product: no product name, no path under `apps/`,
  no tenant concept. Put product-specific steps in the product's own roles.
- The library reads no application environment.
- A test that runs Ansible calls `LagrangeHost.LocalPlay.cmd/2`, not
  `System.cmd("uvx", ...)`. `LagrangeHost.LocalPlay.local?/1` names the runs it
  guards: it refuses `become`, so a task never runs as root on the machine that
  runs the suite, and a working directory that is not scratch.
- A host's `lagrange_loop_repos` rows take their forward from the fleet
  through `LagrangeHost.Fleet.forward_rows/2`: a row forwarding to a check
  host holds no head back (`deployment/FR-1529`).
