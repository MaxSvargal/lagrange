## 1. Brief

- [x] 1.1 Move `Ops.ContextBrief` to `Gatehouse.Brief` with the `brief:` settings and `mix gatehouse.brief`. Verify: tests keyed `verification/FR-047/S1`, `S2`, `S3` over a fixture product; oracle: axonn's brief for `Hosting` is byte-equal before and after.
  - Decided 2026-10-29: gatehouse reads Ash at run time (`spark_is/0`, `Ash.Domain.Info`, `Ash.Resource.Info` under `no_warn_undefined`) and takes Ash only as a test dependency, so a project without Ash still gets every other fact. The apps whose modules are read are the trees' app directory names; `contexts:` and `namespace:` default to `graph:`'s; a context with no layer may call every other (Reelsberry declares none).
  - Oracle 2026-10-29: in axonn's main checkout, with its compiled `_build/dev`, `Gatehouse.Brief` and `Ops.ContextBrief` print byte-equal text and JSON for `Hosting`, `Webhooks`, `Axonn` and `Accounts`.
- [x] 1.2 `--json`. Verify: test keyed `verification/FR-047/S4`; oracle: the decoded map's keys.
- [x] 1.3 Gatehouse usage rules and CHANGELOG Unreleased. Verify: `mix precommit` passes. {no-behavior: docs}
