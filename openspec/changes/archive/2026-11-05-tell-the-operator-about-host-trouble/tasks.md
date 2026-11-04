## 1. Stranded sandboxes alert

- [x] 1.1 Count the `failed` sandboxes and those `starting` past `ApplicationLiveness.hold_ms/0`, and fire, replace or resolve the `sandboxes.stranded:` alert from the minute's `CheckApplications` run; verify `sandbox/FR-305/S1` to `S3`; oracle: records moved through `mark_failed`, `mark_starting` and `mark_destroyed`, counted at now and past the hold.
- [x] 1.2 Run `mix precommit` and `mix openspec.check`; oracle: both exit 0.

## 2. Gateway health and a missing status reader

- [x] 2.1 Print the `gateway` item from `lagrange-status`, read it in `mix host.probe`, and name a missing `lagrange-status` in both tasks; verify `deployment/FR-219/S1` to `S3`; oracle: a stub `systemctl` for the reader and a stub ssh runner answering sudo's "command not found" for the tasks.
- [x] 2.2 Set `lagrange_gateway_unit` in hosting's `roles.exs`; verify `deployment/FR-219/S4`; oracle: the derived `extensions.yml` with and without hosting.

## 3. A release slot's descriptors

- [x] 3.1 Count the product's release slots in `product-descriptors`; verify `deployment/FR-220/S1` and `S2`; oracle: the reader rendered with `render.sh` for a two-slot product, run against a stub `systemctl` and a fake `/proc`, and the alert's own test fed a slot's record.
- [x] 3.2 Run `mix precommit` and `mix openspec.check`; oracle: both exit 0.
