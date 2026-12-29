## Context

`Callers` reads `map.definitions` of the Elixir debug chunk and walks each
clause with `Macro.prewalk`. RESHER's `BeamCalls` does the same walk and
adds the three things this change takes (read for the gap only; its
source is a product's, not copied).

## Decisions

**D1. Additive result.** `read/1` keeps `modules` and `calls`. It adds
`graph: %{nodes, edges, lines}`, `actions: %{{resource, action} =>
callers}` and `ambiguous: [{node, action}]`. The three current callers
(`package_surface.ex:128,980`, `new_exports.ex:150,181`) need no change.
`calls` is derived from the graph's edges, so the two cannot disagree.

**D2. Builder resolution.** The subject resolves when it is a resource
module literal, a `%Resource{}` literal, or the root of a pipeline chain
(the compiler has unrolled `|>`; `Ash.Query.filter/2` expands into a
block whose last expression continues the chain). A variable subject or
action is ambiguous: reported, never guessed, so no action gets a false
caller. `Ash.can?` and `Ash.can` are not entered.

**D3. Tuples.** A tuple reaches arities at least `length(args)`, because
the runner appends arguments. Only scanned modules count, so
`{:ok, :done, []}` is no edge.

**D4. Facade rule.** It reads the graph's edges whose caller module is in
a `lib/` file (`rel` from `map.file`) and whose callee module starts with
`from:`. Routes are matched by longest prefix at a module boundary. It is
config because the verdict is only data: a prefix list and an allow list.
The finding is part of the surface step's failures, not a baseline row: a
violation is fixed, not recorded.

## Alternatives

- **`Boundary`.** It works per module on exports and deps, with no line,
  no capture or tuple, and no routed advice naming the facade. Kept for
  package edges (`point-every-package-edge-downward`).
- **A new `Gatehouse.Graph` of the sources.** Source rules do not see
  macro expansion or `defdelegate`; that is why `testing/FR-305` reads the
  compiler.

## Risks

Reading the graph per function costs memory on a large product. The
existing content-addressed scan cache
(`cache-the-package-surface-scan-by-content`) keys it; the graph joins the
cached value.
