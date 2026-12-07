## Context

See proposal.md, Why. The tree read is `server/main` at `7fcecedd18`.

- `release.sh` runs as three accounts: `build` as `<product>-ci`, `activate` and `rollback` as `<product>-deploy` (the cutover account), and `deploy.sh` calls them through `in_build` and `cutover` (`priv/bin/deploy.sh:195-242`).
- `activate` ends with `cmd_prune_deployed`; `build` ends with `cmd_prune_staged` and pins the sha it just built.
- `deploy.sh` and `release.sh` compile `MIX_ENV=prod` (`deploy.sh:167`, `release.sh:229`). No role declares which other envs the host's CI uses.

## Evidence

Measured on production host 130 on 2026-12-06, read only (the proposal's Evidence holds the figures): disk 119G with 1.7G free; the staged copies and the build tree are the trees this change names.

## Goals / Non-Goals

**Goals:** no staged duplicate of a sealed release, no build env the host does not use.

**Non-Goals:** see proposal.md.

## Decisions

### D1. Decisions of the owner and the orchestrator, 2026-12-06

Recorded from the coordinator's message, which relays earlier owner answers:

- Rollback depth: the owner's 2026-11-18 request in `keep-two-rollback-targets` (`deployment/FR-428`) stands. `previous-2` stays; this change never touches `remember/1`, `step_back/0` or the pins of `prune_dir`. The first draft removed `previous-2`; that part is dropped and the change is renamed `tidy-a-hosts-release-leftovers`.
- Build envs: product CI runs on the production host, so the tidy keeps every env the host's own CI or build uses, derived from one declaration and not from a separate default.

### D2. `tidy` runs as the build account after a good cutover

The staged copy and the build tree belong to `<product>-ci`, so removal must run as that account, not in `activate`. `release.sh tidy` removes `releases/<sha>` for each sha whose `deployed/<sha>` exists and has a `COMMIT` file naming it (the sealed copy is there), and `_build/<env>` of the working directory's build tree for each env outside the kept set. `deploy.sh` calls it through `in_build` after `cutover ... activate` returns 0, so only a successful deploy tidies.

### D3. The kept envs have one source: the product's `product.env`

No role or script declares the host's CI envs today (the search found only the `MIX_ENV=prod` of the build). The one declaration is therefore the product's own `ops/host/product.env`, which `release.sh` already reads through `setting`: `LAGRANGE_BUILD_ENVS`, a word list. When it is absent the default is `prod test`, because the build compiles `prod` and a host's CI tests in `test`; this default is stated here and lives in `release.sh` only. A product whose CI uses another env lists it; the task that adds the default also makes `mix host.deploy`'s preflight (if one reads `product.env` keys) accept the key.

### D4. A tidy failure is a warning

The call is `in_build ... tidy || say "WARNING: ..."`. A failed tidy leaves the files for the next deploy; the deploy's exit status is unchanged. Tolerate, record, retry next deploy.

### D5. The safe set is stated by what stays

`tidy` removes only: `releases/<sha>` with a sealed twin, and `_build/<env>` dirs of non-kept envs. It never touches `deployed/`, `deps`, sources, the kept envs or `/opt/<product>` itself. A sha is validated (`valid_sha`) before its path is built. The build lock is held across a tidy, so it never overlaps a build.

### Reuse record

| Candidate | Use |
|---|---|
| `setting` of `product.env` in `release.sh` | adopted: the kept envs |
| `in_build` and `cutover` in `deploy.sh` | adopted: the tidy call runs as the build account |
| `build_lock` | adopted: tidy never overlaps a build |
| `prune_dir` | adopted unchanged: it still prunes deployed releases |
| a cron job on the host | rejected: tidy belongs to the deploy that made the files |
| dropping `previous-2` | rejected by the owner (D1) |

### Enforcement

A `release.sh` test with a temp layout drives `tidy`; a `deploy.sh` test asserts the tidy runs after a good cutover and its failure does not change the exit status. No host is reached.

## Risks / Trade-offs

- [A product's CI uses an env outside the default] → it lists the env in `product.env`; the first build after a tidy compiles it cold once.

## Migration Plan

1. Ship; the next deploy of each product tidies once.
2. Rollback: revert; nothing else changes shape.

## Forward review

### Related changes

- `keep-two-rollback-targets` (approved, 1 of 2): unchanged and not superseded.
- `prune-releases-and-cap-syslog-on-the-host` (approved): the keep-nothing-unlinked default stays.
- `quiet-the-host-logs`, `sweep-idle-slots-and-workspaces` (drafts, this lane): the other disk hygiene.

### Options

Two-way door: a revert restores the old trees' behaviour.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| Tidy after a good deploy (chosen) | ~60 lines | none | an unlisted env compiles cold once | ~60 |
| Tidy by cron | ~20 lines | none | runs mid-deploy | ~20 |
| Build straight into `deployed/` | ~120 lines | none | changes the digest check | ~120 |

Switch if: a product's CI uses an env outside the default; list it.

### Load and time budget

One pass over `releases/` and `_build/` per deploy: seconds.

### Complexity

O(entries in `releases/` and `_build/`).

### Resource bounds

None.

### Recursion and re-entry

`tidy` is idempotent; the build lock prevents overlap.

### Failure and degraded mode

See D4.

### Security and tenancy

`tidy` runs as the build account, the owner of the files it removes; the cutover account gains no new right and no sudoers entry changes. The sha in a path is validated before use.

### Public interface

One new `release.sh` command, `tidy`, and one optional `product.env` key, `LAGRANGE_BUILD_ENVS`.

### Observability

`tidy` says each path it removed; a failure prints a warning naming it.

### Second and third step

Second: the build tree moves off the host's disk to a cache volume. Third: the staged release is built directly into `deployed/`, which removes the copy and the digest recheck.
