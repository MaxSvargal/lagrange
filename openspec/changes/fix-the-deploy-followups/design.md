## Decisions

### The down drops `concurrently`, and the up is left alone

Disabling the DDL transaction applies to the whole migration, so it would change how the up's `drop_if_exists` runs. Removing the one option changes the down only. A down is a rollback an operator chooses, so a brief lock on `engine_gates` is acceptable there. No other migration in the tree combines `concurrently: true` with a DDL transaction.

### A machine-wide whole claim is refused in two places, through one rule

The server is the only place every claim passes through, so `handle_call({:claim, _})` refuses before queueing. A claim only reaches the server when its module runs, so a module in an excluded tier would pass. `use LagrangeTestKit.Shares` and the kit's case templates therefore add a `@before_compile` hook, which fails the file as it loads, whichever tier runs. It asks the running server, because only the server knows which resources are machine-wide. A case with its own `using` block or its own `claim_tags/1` call gets the claim-time refusal only.

Only the `:exclusive` form is refused. A numeric claim equal to a machine resource's capacity would starve the same way, but `LAGRANGE_TEST_SHARES` changes that capacity per run, so such a refusal would depend on the run. No test in this repository claims a machine share exclusively.

### The watchdog keeps one state per open module

The ask was to clear `last` when a test finishes. One field cannot describe async modules: when B finishes while A hangs, clearing it says nothing is running. A module runs one test at a time, so `running` maps each open module to what it is doing: its setup, a test or between tests. A module leaves the map when it finishes. A module between tests holds a `setup_all` `on_exit` or the next test's start, which is the honest answer. With no module open, the message says so.

### `release_env` keeps what it runs, and the docs change

`pg-upgrade.sh` runs `--tags databases,release_env,unit_hardening` and relies on the tag's role and database work after a major upgrade. The tag on the accounts role's `secrets.yml` exists because `release_env.yml` reads those files. Narrowing the tag would change an upgrade path and is not small. So the moduledoc and changelog say what the tag runs, and that under `--check` those steps skip their writes. The archived design's sentence is corrected too, because readers are sent there for the tag.

### `host.deploy` reports the cutover as its own item

`deploy.sh` exiting 0 is the only cutover fact the workstation has. Exit 0 prints `ok cutover <sha> is serving` before the status items. A failing item then adds `warn redeploy`, raises with exit 3, and swaps a status item's `next: mix host.deploy` for `mix host.status`, because that advice would contradict the warning. A non-zero `deploy.sh` is `fail cutover`, exit 1.

`--no-start` starts nothing and moves no `previous`, so it keeps the plain report and exit 1.

The redeploy itself still moves `previous`: `switch_to` repoints only when the sha changes, but a later release after a bad check still does. Keeping `previous` across a failed check is a larger change and is not part of this one.

A lost ssh connection during `--push` exits non-zero after a cutover that may have happened, so `fail cutover` can be wrong there. Its next command, `mix host.status`, shows what serves.

### `sops` and `age` go in `mise.toml`

`ci/gate.gitlab-ci.yml` installs every tool with `mise install` and names no version, and `mise.toml` says every consumer reads it. So the versions go there, at the ones the host suite passes on. `uvx`, which the same tests need, is not in `mise.toml` either. It stays out of this change because the job's image is not named in this repository and may provide it.

### The refusal sits at the generator, not in the escrow check

`restore.yml` in the accounts role knows the escrow. It runs per product and cannot see whether backups are on or what they need. The `backups` role's `secrets.yml` is where a passphrase gets generated, and it is skipped with backups off. So the refusal runs just before generation, asks whether each file exists, and fires only under `lagrange_restore`. A passphrase already on the host is not regenerated, so it needs no refusal. A separate list would drift, so `lagrange_backup_secrets` marks each secret that encrypts stored copies. That covers `PGBACKREST_CIPHER_PASS`, `RESTIC_PASSWORD` and both rclone crypt values, whose loss has the same effect. The access keys are left out: a new key reaches the same copies once the bucket grants it.

Roles before `backups` have already run when the refusal fires. A restore reruns once the escrow holds the passphrase. Under `--check` the refusal is skipped, because `restore.yml` writes nothing there and every file would read as missing.

### A plain converge refuses where the carrying file exists

A plain converge on a host that lost a passphrase file used to generate a new one. From the code, it then wrote the new value into `pgbackrest.conf`, `restic.env` and the rclone environment, which were the host's other copies of the old one. `stanza-create` and `restic init` would then fail on a repository they could not read, after that overwrite. The rclone crypt sync has no such check.

The carrying file is the marker. Only a converge writes it, and only after the secret exists, so a carrying file with no secret means the secret was lost. `lagrange_backup_secrets` holds the pairing: `encrypts_copies_via` replaces `encrypts_copies` and names the file, so both refusals read one column and no second list can drift. The check is per secret. A host where `pgbackrest.conf` exists and the restic environment does not still generates `RESTIC_PASSWORD`, because `restic init` runs only after that file is written.

The refusal stops the converge before it can overwrite the file, so the old value stays on the host. `pgbackrest.conf` and the restic environment hold it plainly, and the rclone environment holds it obscured. The message says so, and points at the escrow and the product's restore page. Lagrange has no restore page of its own, so it names none by path. An operator who knows no old copies exist deletes the file and converges again.

The access keys stay out, though the same files carry them. A new key loses no copy. It does stop the backups on a host with a local Garage, because `bucket_grants.yml` imports a key only when its name is absent, so the new values never reach Garage. That is a different failure with a different repair, and it is left alone here.

Under `--check` the refusal is skipped, as the restore's is. A marker cannot tell a host that lost a secret from one where an earlier skipped step left the secret unwritten, and a check writes neither.
