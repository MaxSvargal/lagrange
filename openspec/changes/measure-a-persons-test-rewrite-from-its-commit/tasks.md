## 1. Baseline from a person commit

- [ ] 1.1 Write `verification/FR-1302/S1` to `S5` first over fixture repositories (a lane with a person commit by the trailers of design D2, then agent commits), then add to `Gatehouse.Base` a helper that names, for a path, the last person commit in `BASE..HEAD` that touched it, and make `Gatehouse.SourceRules.TestIntegrity` measure the weakened and rewritten checks per file from it, printing the `measured from person commit` line of design D3; verify S1 to S5 and that `verification/FR-1002/S1` to `S7` still pass; oracle: taking the last commit that touched the file whatever its trailers lets S3's incomplete trailers through, and measuring from the person commit's parent leaves S1 blocked.

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate measure-a-persons-test-rewrite-from-its-commit --strict`.
