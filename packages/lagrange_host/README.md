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
- `mix host.fleet add NAME OWNER@ADDRESS --role loop|check --products A,B --dir PATH`:
  adds a host to the fleet file a host repository names with `fleet:` in
  `ops/host.exs`, converges it, records its fleet key and converges the hosts
  sharing a product with it. `mix host.converge` of a host in a fleet derives its
  forwards, inter-host keys, known hosts and heavy-run seats from that file.
  `mix host.fleet seats` writes a workstation's seats file naming the fleet's check
  hosts. `mix host.fleet primary NAME` switches the fleet's git primary to NAME
  (`usage-rules/hosts.md`, "The git primary of a fleet").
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
  It runs every step and lane past a red (`testing/FR-1832`): the unit's
  `GATEHOUSE_KEEP_GOING` is `PREPUSH_KEEP_GOING` from `lagrange_loop_keep_going`
  (default 1), and 1 when the settings hold none; 0 stops it at its first red.
  `--keep-going` sets 1 over the settings and is kept while the run waits in the heavy-run queue; a
  `--nightly` run always keeps going (`deployment/FR-257`).

  The unit starts its first step once the host's 5-minute load is at or
  under `PREPUSH_START_LOAD` (`lagrange_loop_prepush_start_load`; empty, the
  default, reads the core count), and after `PREPUSH_START_WAIT` minutes
  (`lagrange_loop_prepush_start_wait`, default 20) at the latest, with a
  `waiting: load L over T` line a minute in its log. A load it cannot read
  starts the run at once. The log holds `load start L` before the first step
  and `load end L` after the last (`deployment/FR-395`).

  One prepush runs per repository and branch (`deployment/FR-393`): a start of
  another sha of a branch with a live run exits 2 and names that run, and
  `--supersede` cancels it first; a start of the sha already queued or
  running attaches to it and exits as it exits. `--wait SHA` can be repeated,
  and `lagrange-prepush --attach [REPO] BRANCH` waits on the newest run of a
  branch; a killed waiter leaves the run alone (`deployment/FR-394`).

The library reads no application environment.

## The host tasks in detail

What the `host.*` tasks' docs leave out, so `mix help` stays short.

### `mix host.converge`

`--check` adds `--check --diff` and exits non-zero when a refusal stopped the run or a
read-back really failed. It names what a task's failure could not prove, because an earlier
task of its role did not really run, and each name of the release environment a converge
would change, without a value (`deployment/FR-197`, `deployment/FR-198`). A rename conflict
fails it.

`--dry-run` prints the command and the hosts, then
runs it under `--check --diff`, which skips `command` and `shell` tasks. `--host`
limits the run to one inventory host, and the plan names each play of the playbook. An
inventory whose tenants claim one port twice is refused before anything runs, and so is a
generated playbook whose `allocation.yml` is missing or differs from `lagrange_tenants`
(`deployment/FR-228/S5`), and a row the edge parts refuse (`deployment/FR-236`). Every other argument, and every argument after
`--`, goes to `ansible-playbook`.

To reach the hosts through a SOCKS5 proxy, put its URL in the environment, never on the
command line:

    export LAGRANGE_HOST_PROXY=socks5://USER:PASSWORD@HOST:PORT
    # or
    export LAGRANGE_HOST_PROXY_FILE=~/.config/host-proxy.url
    mix host.converge --check

The run gets a control path directory of its own, so a direct ControlMaster left over
from an earlier run is not reused (`LagrangeHost.Proxy`).

### `mix host.deploy`

After the cutover it reads the journal of the product's units and those the registered
roles manifests declare for
the `settle` seconds of `ops/host.exs` (`deployment/FR-221`), and each warning or error
line no row of `ops/host_accepted_logs.tsv` accepts fails the deploy. A row of that table
with no reason refuses the deploy before the push.
At the end of that window it asks the serving release for the sandbox records failed by
a host cause, those starting past the start's hold and the firing operator alerts
(`deployment/FR-223`, `LagrangeHost.Health`); any of them fails the deploy. Then it
requests the `published_sample` of `ops/host.exs` (all by default) of the hostnames whose
environment's latest deployment went live, three at a time, waiting through the starting
page (`deployment/FR-311`, `LagrangeHost.Published`): an answer other than 2xx, the
starting page or the not-published page fails the deploy, the not-published page warns,
and `mix host.sites` requests them again.
A deploy that fails, degrades or meets a health finding appends one `host` row to the
lessons journal when Gatehouse is loaded and the product commits `openspec/lessons.tsv`
(`verification/FR-1014`).

The deploy remote is the git remote `deploy_remote` in `ops/host.exs` names, `origin` by
default; a product whose trunk lives on a CI mirror sets `deploy_remote: "ci"`. HEAD must
be on that remote's default branch, fetched first, so the host never serves a commit that
branch lacks (`deployment/FR-312`); `--allow-unmerged` deploys it anyway. The default
branch is `REMOTE/HEAD`, else what `git ls-remote --symref REMOTE HEAD` names. A checkout
without the deploy remote, and `--dry-run`, are not checked.

A deploy never drops what is live. Before the push it reads the serving commit from the
host's `release` item; when HEAD lacks it, it fetches it from the deploy remote's
`refs/deployed/<host>`, merges it into HEAD and deploys the merge, naming the merged
commits (`deployment/FR-1942`). A conflict aborts the merge, leaves the checkout as it was
and refuses, naming the files; a serving commit the remote does not hold is refused as
unknown. `--replaces SHA`, naming the serving commit, deploys HEAD without it; any other
`SHA` is refused. `--allow-unmerged` does not skip the merge, and a commit the serving one
brings in does not count against the default branch check. After a cutover the deploy
pushes the deployed commit to `refs/deployed/<host>` on the deploy remote, replacing it; a
refused push fails the report while the release stays (`deployment/FR-1943`), and so does
a checkout whose remotes lack the deploy remote, so every clone that deploys names the
mirror the same way; a checkout with no remote at all publishes nothing. `<host>` is
the inventory host name, `--host NAME` or the only platform host.

The deploy ends with a `warn trunk` line naming the live commits the deploy remote's
default branch lacks, and `mix host.status` reports the same item (`deployment/FR-1944`).
The hotfix route is one command: deploy the hotfix branch with `--allow-unmerged`, then
merge the commits that line names into the default branch. A trunk deploy before that merge
still carries the hotfix, since the deploy merges what is live.

The host half holds the deploy lock, so a second deploy is refused while one runs.
The new slot's setup runs the product's boot checks first (`platform/FR-073`), so a
failing check stops the deploy before the switch and its lines print here.

`--dry-run` prints the push, the remote deploy and the status command, and runs none.
`--json` prints the status items as JSON lines; a failing one names its next command.
The `digest` item names the content digest the build printed, the one
`release.sh activate` checks and a staging tag records.

A failed cutover exits 1. A good cutover whose later check fails exits 3 and warns that
one more deploy is the last before a rollback: the host keeps two rollback targets,
`previous` and `previous-2`, so the release before this deploy stays reachable through
one more deploy and no further (`deployment/FR-200`, `deployment/FR-428`). `--no-start`
has no cutover and exits 1.

### `mix host.probe`

With `--loop` it instead reads, as the loop owner over SSH, what a loop
run would miss (`deployment/FR-251`): the pinned tools, `inotifywait` and the inotify
floor, `bwrap`, the loop database, each mirror and clone, the rootless Docker engine with
`buildx`, `socat`, the `phx_new` archive, a test server named by the host, and the agent CLI
sign-in of each Claude account. It prints one row per item and fails when one row fails.

With `--capabilities` it instead prints each sandbox capability as the serving account
sees it, with the hardening tier, and fails when a gating one is missing
(`deployment/FR-233/S2`).

### `mix host.rehearse`

An argument naming a Molecule scenario of the product's `ops/ansible/molecule` or the
package's runs that scenario against a systemd container, built from the package's
`Dockerfile.molecule` when the image is missing. In a directory without `ops/host.exs`,
as the Lagrange checkout, a package's scenario runs against the demo product root the
package ships (`LagrangeHost.demo_root/0`, `deployment/FR-226`).

A fixture rehearsal builds releases, so it takes the machine's heavy-run turn
(`Gatehouse.HeavyRun.turn/2`) when Gatehouse is loaded, as a scenario does
(`testing/FR-1008`).

### `mix host.scenarios`

In `render`, a name undefined where a task uses it fails the
run, naming the scenario, the file, the line and the name. A name the scenario's
`molecule.yml` lists under `provisioner.lagrange_render_unbound`, with a reason, is
printed and does not fail it.

## License

MIT. See `LICENSE`.
