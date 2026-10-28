# Gatehouse usage rules

- Configure gates in `.gatehouse.exs` at the project root; an unknown key
  fails with the known ones listed.
- Alias `precommit` and `prepush` to `gatehouse.run precommit` and
  `gatehouse.run prepush`, and run `mix precommit` before each commit.
- A check that only advises implements `blocking?/0` returning `false`: its
  findings print and the step passes.
- `mix gatehouse.fix` runs each failed step's fix; a step whose fix is text
  prints it.
- `mix gatehouse.affected` selects tests by the modules they load; a test
  that reads a file at runtime names it in `globals:`.
- `:"deps.audit"` belongs in `prepush`: it runs `mix hex.audit` and `mix
  deps.audit` (add `mix_audit`), and fails on a finding `deps.accepted` does
  not name. Clear an advisory with an in-range `mix deps.update`; accept one
  only with a row and its reason, and remove a row once it matches nothing.
- `:registries` fails on an Oban queue, config key, env var or test
  subject declared and never used, or used and never declared. In a
  product, name its env template in `registries: [env: [template:]]` and
  CI-only variables in `ci_env:`; list readers other than `Application`
  in `config: [readers:]`. Run `mix gatehouse.registries --write` once to
  baseline what exists, then fix rows rather than add them.
