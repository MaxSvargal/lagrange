## Why

All 15 host roles live in `lagrange_host/priv/ansible/roles`, whatever
they serve:

- `confinement` names sandbox or bwrap in 23 files, and `gateway` in 11.
  `gateway` exists only for app hosting. `confinement` is two things: its
  kernel facilities, AppArmor bwrap profile, rootless sandbox and swap/OOM
  tasks (`tasks/kernel_facilities.yml`, `apparmor_bwrap.yml`,
  `rootless_sandbox.yml`, `swap_and_oom.yml`) serve every bwrap user
  (`lagrange_browser`, `lagrange_model_access`'s CLI launcher and
  Reelsberry's `media/command.ex` through `ExSandbox.Hardening.Confinement`);
  its build slice, gateway slice and sandbox OOM readback
  (`build_slice.yml`, `gateway.yml`, `sandbox_oom_readback.yml`,
  `files/axonn-sandbox.slice`) serve hosted apps only.
- `databases` creates the sandbox database roles beside the product's.
- `escrow` is the sops escrow of host secrets, which is generic.

axonn's `ops/ansible/site.yml` lists 18 roles in order by hand, its own
included: `builder_platform`, `builder_storage`, `buildtools`, `runtime`,
`registry` and `ci`. Reelsberry has no `ansible`, `site.yml` or deploy
script at all. `git ls-files` shows only `release.ex`. So a second product
has nothing to start from.

`bootstrap.sh:131,133` runs `cd axonn-host/ops/ansible`.
`pg-upgrade.sh:86` reads `ops/host/product.env` relative to the cwd.
Both scripts assume axonn's checkout layout.

Depends on: `split-the-platform-package` (roles ship in their extension's
package), `own-names-by-their-reader` (per-product role names).

## What Changes

- **Kernel host roles stay in `lagrange_host`:**
  - base, access, accounts and firewall;
  - databases (the product database and role only);
  - confinement's generic part: kernel facilities, AppArmor bwrap,
    rootless sandbox, swap and OOM;
  - platform, backups, alerting, drift, wireguard, escrow, objects,
    storage and toolchain.
- **Extension roles ship in their package's `priv/ansible/roles`:**
  - `lagrange_hosting`: confinement's sandbox part (build slice, gateway
    slice, sandbox OOM readback), gateway, the sandbox part of databases, and axonn's `builder_platform`, `builder_storage`,
    `registry` and `runtime/sandbox_prewarm`;
  - `lagrange_browser`: axonn's `runtime/browser`. Browser is a library,
    not an extension, so its roles run when the product depends on the
    package;
  - `lagrange_model_access`: `buildtools/agent_cli` and
    `buildtools/media_programs` (ffmpeg), which Reelsberry also needs.
- **Product roles stay in the product.** axonn keeps `ci`, the runners for
  its own repository.
- **`mix lagrange.host.playbook`** writes the product's `site.yml` and
  `group_vars/all/extensions.yml` from the declaration's extension list.
  It puts kernel roles first, then each extension's roles in registration
  order, then the roles of the libraries the product depends on, then the
  product's own roles from `ops/ansible/roles`. A second run writes the same
  bytes; `--check` exits non-zero when the committed files differ.
- **The scripts take paths.** `bootstrap.sh` and `pg-upgrade.sh` take the
  product root and the playbook from `ops/host.exs`, not from the cwd or a
  fixed `axonn-host` directory.
- **Molecule coverage per role.** Today 4 scenarios (default, backups,
  escrow, gateway) cover 15 roles. Each extension package gets one
  scenario that converges its roles over the kernel's.

## Non-Goals

- Changing what a converge does on axonn's production host. The generated
  playbook must equal today's role order.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-095`. A product's host playbook is
  derived from its extensions.

## Impact

The `lagrange_host` roles and scripts, the extension packages' `priv`,
and axonn's `ops/ansible`.

## Consumers

- axonn: production, with the playbook diff empty.
- Reelsberry: its first deploy (`deploy-to-a-host`).

Cost: one mix task and role moves. Escape hatch: a product keeps a
hand-written `site.yml`, and the task reports how it differs.
