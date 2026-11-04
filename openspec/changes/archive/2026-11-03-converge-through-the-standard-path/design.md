# Design

## Decisions

### The name table decides the provisioner role

`derive/7` takes `named`, the variables whose value the table decides, and `vars/2` writes one key per name, so a product's own manifest setting the same variable no longer emits a duplicate YAML key. Later manifests win over earlier ones, and `named` wins over both. `named` turns on no variable a registered manifest leaves out, so a product without `lagrange_hosting` gains no key. The playbook's group vars outrank role defaults and inventory `group_vars/all`, and an inventory host variable still outranks them, so an old host variable keeps working until the product removes it.

### Check verdicts live in a callback, refusals in the role

The play keeps `ignore_errors: "{{ ansible_check_mode }}"`. It came with `c1f22576` and `27556261` shows what it protects: a task can fail under `--check` only because an earlier task did not really run (`deployment/FR-096/S4`).

Refusals carry `ignore_errors: false`, the form the budget preflights already had, so ansible's own exit and `failed=` are honest for them, in a bootstrap or drift run too. Each refusal's input must be readable under a check. Each one is static or reads with `check_mode: false`.

Read-backs stay under the play's `ignore_errors` and the `lagrange_check` callback classifies each ignored failure. An assert or fail counts when it really evaluated and nothing earlier in its role, on its host, would have changed or was skipped for the check. Every other ignored failure is unproven, a warning. A line of the report holds a task's name, its role and its host, and no result.

### A cross-role read-back stays out of a check

A real run on a fresh container gave one false positive, `Read-back, the serving account exists`, which reads what `accounts` would have created. It takes `when: not ansible_check_mode`. A missing account still shows on a check, as the `accounts` role's change.

A converged host's check gave no false positive either: in a container converged through `databases`, ansible exited 0 with `failed=0`, the check counted the one real failure (no release installed), and each later failure was unproven.

### An empty crypt secret skips the rclone read

The same run hung. `ansible.builtin.shell` leaves stdin open when its `stdin` is empty, so `secret=$(cat)` waited forever on a host with no crypt secret. The task now skips such an item, and the template it feeds already renders an empty value for a skipped one.

### The preflight runs inside the check, from the converge's own filter

`lagrange_env_differences` lives beside `lagrange_env_overlap` and reads the same rendered template, `lagrange_env_renames` and current file, through the same `_carried`. The role prints the rows from a task named for it, and `CheckReport` turns them into items. A conflict fails. A difference warns, because rotating a secret is legitimate. A URL compares decoded, because that is how the release reads it.

It stays in the role's position, not `pre_tasks`, because the template reads role scope and an `always` task would refuse tagged runs. A real converge still changes earlier roles before it refuses, so `--check` is the step that sees conflicts before any change. `mix host.converge --check -- --tags release_env` asks this too. The tag is not environment-only, and without `--check` it generates secrets, sets the platform database roles and stops an epmd off loopback.

### `mix host.status` gains readiness and nothing else

It already covers the release links, failed units, backup signals, drift, volumes and the sandbox launch. `host-precheck.py` also read unit states, which `ready` closes. Archive mode reaches the operator through `--check --diff` on the cluster configuration, pgBackRest through `backups`, and roles, jobs, migrations and WAL size are not status items on any product today, so they are not added here.

### The `registry` role is deleted

Nothing uses it. No Caddyfile in Lagrange or in a product imports `/etc/caddy/registry*.caddy`, no `/hex/` consumer, `REGISTRY_READ_KEY` or `hex.repo` remains, and `2026-11-02-standardize-the-product-connection` defers a private registry to a spike. A product's `site.yml` drops the role on regeneration. Files on a host stay inert, and no cleanup task runs for them.

### Scenario ids

`deployment/FR-196` to `deployment/FR-199` are taken from the top of the range, since another line allocates ids at the same time.

## Alternatives

Removing the play's `ignore_errors` and fixing each cascade. A host in partial state cannot be enumerated, and it breaks `deployment/FR-096/S4`.

`ignore_errors: false` on every read-back. A check would stop at the first, which truncates what drift grades.

Treating one change anywhere on the host as disturbing every later read-back. One drift would disable all proof, which is the defect this change removes.

A separate `mix host.env-diff` task. It would need the rendered template with role scope, which is a second copy of the converge.
