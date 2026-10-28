## 1. Roles

- [ ] 1.1 Move confinement's sandbox part (`build_slice.yml`, `gateway.yml`, `sandbox_oom_readback.yml`, the sandbox slice), gateway and the sandbox database tasks into `lagrange_hosting`, keep confinement's generic part in `lagrange_host`, and the browser and media/agent-CLI tasks into their packages. Verify: the molecule default and gateway scenarios converge unchanged.
- [ ] 1.2 `mix lagrange.host.playbook`. Verify: tests keyed `deployment/FR-095/S1`, `S2`, `S4`, `S5`; oracle: axonn's role list and file bytes.
- [ ] 1.3 `bootstrap.sh` and `pg-upgrade.sh` read the product root and playbook from `ops/host.exs`. Verify: test keyed `deployment/FR-095/S3`.
- [ ] 1.4 One molecule scenario per extension package. Verify: `mix host.graders` lists one per package.
