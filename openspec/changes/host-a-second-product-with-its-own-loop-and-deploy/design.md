## Context

The dev server `130.17.17.61` (16 CPUs, 31.3 GiB) is declared by its host repository as `kind: :loop_host`: one loop owner `dev1`, the Claude pool `dev1` and `dev2`, one repository row `lagrange` with `prepush: true` and `watch: true`, and `lagrange_loop_group: resher`, the group that already owned `/srv/git` (`converge-a-loop-host-in-one-command`, design D6). The mirror `/srv/git/resher.git` exists and holds `main`.

RESHER today is a plain Phoenix application: no Lagrange dependency, no `.gatehouse.exs`, no `ops/host.exs`, and no `mix lagrange.loop` task. Its change 151 (`move-onto-lagrange-platform`, approved, no task done) makes it a Lagrange product, and its change 166 (`run-development-through-lagrange-loop`, draft) adds the loop config and the dependency on `lagrange_loop`. Until then neither a RESHER loop nor a deploy through `mix host.deploy` can run, whatever the host offers.

What each part of the owner's request needs:

| Need | Existing path | Missing |
|---|---|---|
| RESHER's loop, held | a `lagrange_loop_repos` row with `watch: false` under the loop owner (`deployment/FR-264/S1`) | nothing on the platform side; RESHER 166 for a unit to exist |
| automatic deploy | `staging: [host:]` in the product's loop config (`coding-loop/FR-045`), rollback and hold (`coding-loop/FR-046`, `deployment/FR-026`) | the dev server as an inventory host of RESHER, and RESHER 151 |
| RESHER's own account, database, port, slice, secrets | a tenant row of a host repository: `accounts`, `databases`, `platform`, allocation (`host-owns-the-machine`), secrets generated on the host (`lagrange_framework_secrets`) | a loop host may not list tenants (`deployment/FR-247`) |
| isolation from the Lagrange loop | separate serving account and release slice; the owner's `prepush.slice` ahead of `app.slice` (`deployment/FR-294`) | the loop group name collides with the tenant's account |

## Decisions

### D1. A loop host with tenants runs the host play, then the loop play

`LagrangeHost.Inventory.plays/2` returns `[:host, :loop]` for a `kind: :loop_host` declaration that sets `lagrange_tenants`, and keeps refusing `lagrange_host` there: a loop host is a machine, never another machine's tenant. `LagrangeHost.Playbook` already writes one play per entry of that list into `site.yml`; the host play targets the `platform` group, so the machine is listed under both `platform` and `loop`.

The host play goes first so the tenant's accounts, database and release exist before the loop play reads the machine, and so the loop play's last word on the shared roles (`base`, `toolchain`, `access`, `databases`, `confinement`) is the same as today's. The alternative, a third `kind:` for a mixed host, duplicates the two plays' selection for no difference in what runs.

### D2. One bwrap profile file on a loop host, the loop's

`confinement`'s `apparmor_foreign.yml`, run by the loop play with `lagrange_aa_remove_foreign: true`, removes every unowned profile attaching `/usr/bin/bwrap` except `<lagrange_product>-bwrap`, and the loop play's product is `lagrange-loop`. With tenants on the machine the host play would write a `<product>-bwrap` the loop play then deletes, and the next host play would write it back: two converges that undo each other. Keeping both files is no answer either: each declares `profile bwrap /usr/bin/bwrap`, and a boot-time load that adds profiles can fail the second.

So a machine in the `loop` group holds one file, the loop's. `confinement` names the product whose file holds the bwrap profile, `lagrange_aa_bwrap_product`: `lagrange-loop` in the `loop` group, the play's own product elsewhere. The host play there writes, loads and checks only its `<product>-unshare`, and its foreign check keeps the loop's file and tolerates its own former `<product>-bwrap`, so a machine that became a loop host converges instead of refusing. The loop play, which runs next, keeps only `lagrange-loop-bwrap` and removes the former file. The first converge of a fresh loop host with tenants loads `bwrap` in the loop play, a few tasks after the host play; a tenant release starting in between runs without the profile until then.

### D3. The firewall moves into the declaration

The loop play does not touch the firewall (`deployment/FR-247`); the host play's `firewall` role writes `/etc/nftables.conf` with a drop policy and 22, 80 and 443 open. The dev server's firewall is hand-made `ufw` with an RDP rule for the owner's address. The first converge with a tenant replaces it, so the RDP rule is lost unless it moves into the declaration or RDP goes through an SSH tunnel. The role takes the rows in `lagrange_firewall_inbound` (`deployment/FR-298`): a port, `tcp` or `udp`, an optional source address or CIDR and a comment each, rendered after the SSH row, `ip6 saddr` for an IPv6 source. The dev server lists the owner's RDP row there before its first converge with a tenant. A malformed row fails the play in an assert before the ruleset is written, so a typo never leaves the machine with a ruleset it did not mean.

### D4. The loop group is never a tenant's account

The `accounts` role creates a tenant's serving account named after the tenant, with a primary group of the same name, and `-ci` and `-deploy` accounts. A loop group with one of those names would make the served release a member of the group that writes every mirror, so a compromised release could push to the loops. The check runs with the loop rows, before any command, and names the group and the tenant. The dev server renames its group from `resher` to the role default `loopers` before RESHER becomes a tenant; the converge already moves the mirrors to a new group without touching refs (`deployment/FR-247`, design D6 of `converge-a-loop-host-in-one-command`), and `dev1` and the pool user `dev2` join it. Any other user that pushes to the mirrors joins it by hand or through `mix host.person add`.

### D5. Priority stays with the main proof

A tenant's release runs in its system slice with the `platform` role's memory ceiling. The loop's work and the main proof run under the owner's user manager, where `prepush.slice` is weighted ten to one over `app.slice` (`deployment/FR-294`). Both sit at systemd's default weight at the top level, so a busy release takes at most an equal share against the whole user tree. A per-tenant loop slice is `budget-each-loops-machine-share`.

### D6. A repository row's env goes to a file its unit reads

RESHER's loop needs `RESHER_LOOP_PUSH`, `MIX_TEST_PARTITION` and a database URL that differ from Lagrange's loop under the same owner, so the account-wide `~/.config/lagrange/loop.env` that `Lagrange.Loop.ServiceUnit` already reads cannot carry them. A row's `env` goes to `~/.config/lagrange/<row>.env`, mode `0640`, and a systemd drop-in `<unit>.d/20-row-env.conf` adds it as a second `EnvironmentFile=`, so `ServiceUnit` and `mix lagrange.loop setup` stay as they are and a later setup that rewrites the unit keeps the drop-in. A loop host holds no credential (`deployment/FR-247`): the loop rows check refuses a variable named like one and a URL with a password, before any command, without echoing the value; the database is reached by peer or socket auth. A changed file restarts a watched unit as moved code does.

### D7. A row's foreign urls fetch from the mirror through one included git file

RESHER depends on `https://github.com/GravitinoUp/lagrange.git`, and a loop host fetches from its mirrors, never from a forge with a credential. A row's `git_insteadof` lists such urls; each resolves to the mirror named by its last path segment, which the rows check requires to be a repository row. The role renders every rewrite into one root-owned file, `lagrange_loop_insteadof_file`, and adds it as an `include.path` to the global git config of the loop owner and each pool user, running as the account, once. The file is the declared state: a url dropped from the rows drops out of it, and with no url left the file goes and the include points at nothing, which git ignores. Writing `url.*.insteadOf` keys into each `~/.gitconfig` instead needs a diff of each account's keys to remove stale ones; `/etc/gitconfig` would rewrite the urls for tenant accounts that cannot read the mirrors.

## Open Questions

- **Q1. One loop owner, or a loop account per product?** The owner's brief of 2026-11-10 asks for an OS account `resher` that runs RESHER's loop. `deployment/FR-264` (owner, 2026-11-08 and 11-09) puts every product loop on a host under one owner, with the Claude accounts pooled. Options: (a) keep `FR-264`: RESHER's loop runs as `dev1` in `~/loops/resher`, the account `resher` is the serving account the `accounts` role creates; (b) reverse `FR-264` for a per-product loop owner: a new change across `LoopRows`, `loop_host`, `databases` and the probe. Recommendation: (a). Answered by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: (a); RESHER's loop runs as `dev1` in `~/loops/resher` and `resher` is the serving account.
- **Q2. A Claude account for RESHER?** Under `FR-264` a further sign-in is a `lagrange_loop_claude_accounts` row with a `dir`, and every loop on the host spreads turns over it, Lagrange's included. Options: (a) add `{name: resher, dir: ...}` to the pool once the owner signs it in; (b) no row until a product may pin its turns to an account. Recommendation: (b), since the pool has no per-product pinning and a signed-out row costs a refused turn before its hold. Answered by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: (b); no pool row until a product may pin its turns to an account.
- **Q3. The RDP rule.** Answered by the orchestrator on 2026-11-10: (b), a firewall row for extra ports from an address, in this change (`deployment/FR-298`, task 1.4), since the role purges `ufw` and the owner's RDP rule must survive the first converge.

## Measurements

None yet.
