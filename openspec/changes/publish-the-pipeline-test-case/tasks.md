## 1. Publish

- [ ] 1.1 Check whether `gatehouse.api` sees test-only modules; if not, let it snapshot them from the test build. Verify: `mix gatehouse.api --write` lists `Lagrange.Engine.Test.Case`.
- [ ] 1.2 Drop the internal tier on the case, `bind/2` and `script/2`; regenerate the snapshot. Verify: renaming `bind/2` locally makes `mix gatehouse.api` raise. {no-behavior: tier metadata}
