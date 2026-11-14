Recommended: none
Blast-radius: contained
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# Run `mix lagrange.upgrade` in axonn and reelsberry, merge each result to the product's `main`, then run `mix lagrange.canary`; verify the canary passes for both products with `lagrange_platform` still present; oracle: copying axonn's `"#{@lagrange}/packages/..."` line into reelsberry, which defines no `@lagrange`, fails reelsberry's compile.

Task 2.1 of tasks.md.
