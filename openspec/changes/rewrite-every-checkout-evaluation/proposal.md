## Why

The upgrade that moves a product off `lagrange.exs` matched two textual
forms of its evaluation in a fixed set of files. axonn evaluates the file in
36 files, mostly as `elem(Code.eval_file("lagrange.exs", @root), 0)`, in
tests, a mix task and lib code. Neither form matched it, so the upgrade
would have deleted `lagrange.exs` and left 36 callers that no longer
compile or run.

## What Changes

- The upgrade reads every `.ex` and `.exs` file in the product, skipping
  `deps`, `_build` and `node_modules`. It finds an evaluation by its AST: a
  pipe or a nested call, with one argument or two, and any relative prefix.
- In `mix.exs`, a config file, a root `.exs` script, or a project that does not
  reach `lagrange_kernel` through its Lagrange packages, an evaluation becomes the inline `LAGRANGE_PATH`
  expression. Elsewhere it becomes `Lagrange.Product.framework_root/0`, a
  new public function. It returns the checkout that holds the current Mix
  project's `lagrange_kernel`, else the one the kernel was compiled from.
- A list or `~w` sigil that names `lagrange.exs` drops it, since the file
  is gone, and a module attribute only the evaluation read goes with it.
- The upgrade keeps `lagrange.exs` while any source still names it, and it
  reports each such place by file and line. `Lagrange.Product.Wiring.findings/1`
  reports the same places.

## Non-Goals

- Rewriting code that builds the file's path at run time and reads it. The
  upgrade reports that code; it does not guess what it does.
