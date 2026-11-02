## Decisions

### The backup before setup is one product's dump, in its own unit

The gap asked for the `product-dumps` unit. That unit dumps every product on the host and exits 1 when any dump fails, while `deployment/FR-094` says one product's failed backup stops no other product's deploy. It carries `lagrange_product`'s name, so a co-hosted product has no unit under its own name, and it stays installed when backups are turned off. So the role installs `<product>-backup-before-setup.service` per listed product, running the same dump script with that product's name. With one product it does the same dump. The unit exists exactly while `lagrange_backups_enabled` is true, so `release.sh` reads one fact, the unit's presence, for both "backups are off" and "this host is fresh".

The dump's temporary file carries the pid, because a deploy can now run during the 02:15 timer.

The unit has no `OnFailure` signal. The nightly state records the nightly dump, and a failed deploy reports itself.

`--in-place` backs up before it stops a slot, because its failure must leave the old release serving. `rollback` and `--no-start` run no setup, so they take no backup.

The cutover account starts the unit through sudo, so the sudoers template gains one exact line.

### The previous release environment is one file with a convergent lifetime

`backup: true` makes a timestamped copy with the file's mode and owner. The role moves it to `<product>.env.previous`, so there is one known path and copies do not pile up. A converge that changes nothing, over a file with no `# lagrange_env_overlap ` marker, removes it. So the contraction converge, which drops the old names, keeps the file a rollback needs, and the next converge removes it. An operator who wants the copy gone runs one more converge. Check mode removes nothing, so `--check` reports no drift for it.

### The restore guard reads every product's units

Clusters are shared, so an in-place restore of a cluster affects every product on the host. The guard asks for `<product>.service`, `<product>@a.service` and `<product>@b.service` of each listed product, by state rather than by `--quiet`, and treats any state but `inactive`, `failed`, `unknown` or none as running. That is the same set `settle_draining` in `release.sh` uses, and it refuses over a slot still draining. The single variable is deleted, not kept beside the list. No product overrides it.

### Operator settings join the existing `ENV.` keys

`collect.yml` already turns the environment into `ENV.<NAME>` keys, `restore.yml` already seeds the environment from them, and `drift` already compares them. Adding the declared names to that selection is the smallest form. The whole environment is not captured, because derived values change at each converge and would churn the escrow. `lagrange_escrow_env_derived` still wins, so a name in both lists stays out. Values go under `secrets`, which sops encrypts. `digests` stays in clear, as it does for every key, so a low-entropy setting's value can be guessed from its digest by a reader of the repository. That is accepted for a setting. A real secret is high-entropy, and its name matches the pattern anyway.

### A setting is checked as ciphertext, not by grepping its value

The read-back greps every secret value as a fixed string in the file. A setting can be `en` or `1`, which the file's ciphertext can hold by chance, so that grep would refuse a correct escrow. A declared setting leaves the grep's input. In its place, every value under `secrets` must start `ENC[` in the document `sops` returned, checked before the file is written, so a rule that leaves values clear writes nothing. `digests` stays clear, so a setting's digest in the tree can be guessed from a short list. That is why the list is for settings, and a real secret keeps a name the pattern matches.

### The read-back skips when there is no value to grep for

A host that holds only settings has an empty pattern list, and `command` with an empty `stdin` leaves the child's stdin open, so `grep -f /dev/stdin` can wait forever over SSH. The task skips instead, as `backups/tasks/objects.yml` does. A local play closes stdin and cannot hang, so the test asserts the skip rather than a timeout.

### The `escrow` scenario holds its own declarations

The wrapper test gives it a repository with no `ops/secrets` and an empty inventory. The required secret, the derived name and the setting are declared in the scenario's vars, and its setting value is long enough that finding it in the drift output means a leak.

### The tests that need `age` and `sops` fail when the tools are absent

The host package's suite already needs `uvx` and `docker`, with a named `flunk` as the precedent, so a missing tool shows as a failure rather than as a skip that reads as a pass. These tools stay out of `mise.toml`, which holds neither `uvx` nor `docker` either, so pinning two of the suite's four outside tools would not make the suite run where it does not run today. The `escrow` scenario gets a wrapping test so that its oracle reruns from the suite.

### `mix host.escrow_init`, not `host.escrow.init`

Host tasks are flat with an underscore (`host.pg_upgrade`). Keys default to `~/<release>-age`, outside any checkout, and `--keys` chooses another. A key directory that resolves inside the repository is refused, symlinks followed. Every refusal happens before any write. `age-keygen` writes the private files, so they are never in the task's memory, and it takes the public key from each file with `-y`. Mode 0600 is set and read back. The escrow role creates `ops/secrets`, since a fresh repository has none.

### The alert secrets stay a one-time rename

The role's refusal and rename message stand, as decided. Only the changelog line changes.

### The change's ids start at FR-145

A sibling line allocates deployment ids at the same time, so this one takes `FR-145` to `FR-149` from the top of the free range.
