# LagrangeHost

A product's production host, run from the product's own data:

- `priv/ansible/roles`: the kernel's Ansible roles (base, firewall, accounts,
  the product database, confinement's bwrap facilities, backups and the
  rest). A role names no product. An extension package ships its own roles
  in its `priv/ansible/roles` (hosting's sandbox and gateway roles, model
  access's agent CLI and ffmpeg, the browser's playwright).
- `priv/ansible/roles/roles.exs`: the roles a roles directory runs, in order,
  with their tags. An extension package's names its extension module, and
  may name `parts` a kernel role includes from inside itself; a product's
  `ops/ansible/roles/roles.exs` lists its own roles.
- `priv/ansible/molecule`: the Molecule scenarios for those roles; each
  package keeping roles keeps its own.
- `priv/bin`: `release.sh`, `bootstrap.sh` and `pg-upgrade.sh`. The last two
  take the product root as `--root DIR` or `LAGRANGE_PRODUCT_ROOT` and read
  the release and playbook from its `ops/host.exs`.
- `LagrangeHost`: reads the product's `ops/host.exs` and builds the
  `ansible-playbook` command. Its roles path is the product's roles, then
  this package's, then every package's on the code path, so a product role
  shadows a package role of the same name.
- `LagrangeHost.Playbook`: derives the product's `site.yml` and
  `group_vars/all/extensions.yml`: the kernel's roles, then each registered
  extension's in registration order, then each library's, then the
  product's. `mix lagrange.host.playbook [--check]` (in `lagrange_kernel`)
  writes them or names the files that differ.
- `mix host.converge [--check] [-- args]`: runs that command. With
  `LAGRANGE_HOST_PROXY=socks5://USER:PASSWORD@HOST:PORT`, or
  `LAGRANGE_HOST_PROXY_FILE` naming a file that holds that URL, it reaches the
  hosts through the proxy, with a control path directory of its own so a direct
  ControlMaster is not reused. The credential stays out of every argument list.
- `mix host.escrow_init [--keys DIR]`: creates a product's operator and
  recovery age keys outside the repository and writes `.sops.yaml`, once. Move
  the keys offline and commit the file before the `escrow` tag runs.
- The `host.*` tasks report items, `ok|warn|fail ITEM DETAIL`, each failing
  one followed by `next: COMMAND`, the command that moves it forward.
  `--json` prints one `{status, item, detail, next}` object per line, with
  the commands' own output on stderr (`LagrangeHost.Report`). `converge`,
  `deploy`, `pg_upgrade` and `rollback` take `--dry-run`, which prints the
  host and the commands and runs none; `converge --dry-run` then runs under
  `--check --diff`, which skips `command` and `shell` tasks.
- `mix services.outdated [--pin FILE]`: compares the `LAGRANGE_*` pins, the
  framework's `services.env` with the product's merged over it, with upstream's
  apt indexes and tags, and fails naming each pin behind with the lines to paste.
  It needs `docker buildx`, `curl` and network access.
- `lagrange-prepush [--keep-going] [--supersede] [REPO] BRANCH [SHA [SINCE|--nightly]]`
  (role `loop_host`): proves a branch on the loop host in a detached user unit.
  Its test step stops at the first red lane: the unit's `GATEHOUSE_KEEP_GOING`
  is `PREPUSH_KEEP_GOING` from `lagrange_loop_keep_going` (default 0), and 0
  when the settings hold none. `--keep-going` starts every lane after a
  failure and is kept while the run waits in the heavy-run queue; a
  `--nightly` run always keeps going (`deployment/FR-257`).

  One prepush runs per repository and branch (`deployment/FR-393`): a start of
  another sha of a branch with a live run exits 2 and names that run, and
  `--supersede` cancels it first; a start of the sha already queued or
  running attaches to it and exits as it exits. `--wait SHA` can be repeated,
  and `lagrange-prepush --attach [REPO] BRANCH` waits on the newest run of a
  branch; a killed waiter leaves the run alone (`deployment/FR-394`).

The library reads no application environment.

## License

MIT. See `LICENSE`.
