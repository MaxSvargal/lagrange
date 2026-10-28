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
- A public function the diff adds with no caller in `lib/` outside its module
  fails the `new_exports` source rule: make it `defp`, add `@doc false`, or
  name it in the package's usage rules. List behaviours a framework calls by
  name under `package_surface: [callbacks: [...]]`.
