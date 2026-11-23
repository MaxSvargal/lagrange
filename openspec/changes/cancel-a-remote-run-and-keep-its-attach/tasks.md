## 1. Cancel and reattach

- [ ] 1.1 Write testing/FR-1502/S1 in
  `packages/gatehouse/test/gatehouse/heavy_run/remote_cancel_test.exs` and S2
  in `packages/gatehouse/test/gatehouse/heavy_run/remote_attach_test.exs`
  first, red on the base; then add `cancel` across the remote hop and the
  loop host script, and reconnect in `attach` `{tokens: 60000}`

## 2. Gates

- [ ] 2.1 `mix precommit` green; `mix openspec.check` clean `{tokens: 5000}`
