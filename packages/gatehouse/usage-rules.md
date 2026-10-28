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
- `mix gatehouse.brief <Context>` prints what to know before editing a
  context; `brief: [trees: [{app, lib}], tests: dir]` says where contexts
  live, and `contexts:` and `namespace:` default to `graph:`'s.
- `mix gatehouse.codemap --write` regenerates the codemap's table; edit a
  package's `mix.exs` description or a context's `@moduledoc`, not the row.
