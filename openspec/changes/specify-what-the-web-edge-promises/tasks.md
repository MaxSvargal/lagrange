## 1. Link

- [ ] 1.1 Tag the security header tests `web-shell/FR-421/S1` to `S3`; verify `mix gatehouse.step "scenario links"` reports them linked once the change archives.
- [ ] 1.2 Tag the `same_origin?/2` tests `web-shell/FR-422/S1` and `S2`; verify the same way.
- [ ] 1.3 Write `test/lagrange_web/internal_endpoint/guard_test.exs` for `web-shell/FR-423/S1` and `S2`; verify `S1` fails with `loopback?/1` answering true for every address. {tier: standard}

## 2. Close

- [ ] 2.1 Run `mix precommit` and `openspec validate specify-what-the-web-edge-promises --strict`.
