## 1. Follow the upstream

- [ ] 1.1 Write `coding-loop/FR-268/S1`..`S5` first in `packages/lagrange_loop/test/lagrange/loop/base_follow_test.exs` with a temp bare remote and clone; S1 and S5 are red on `main`. Then add the local-branch case to `Lagrange.Loop.Git.fetch_base/2` by design D2..D5. Verify the file and the whole `lagrange_loop` suite pass with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test`.

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `mix openspec.check` and `openspec validate follow-the-loop-base-upstream --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
