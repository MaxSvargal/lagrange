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
- List the shipped source rules (`Gatehouse.SourceRules.AshWay` and the
  others) among your rule modules and configure them under `source_rules:`;
  a file a rule permits goes in a row of the `seams:` file, with its reason,
  not in a local copy of the rule.
