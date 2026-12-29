## 1. Seed

- [x] 1.1 Add the pure `Gatehouse.Graph.Ranks.seed/2`: within each layer, the missing layer included, condense the unranked contexts' cycles, rank each one above the highest rank it names, keep every hand rank, and return the ranks with the edges `Contexts.upward/2` still flags; verify `verification/FR-997/S1`, `S2` and `S3` at the function; oracle: ranking per layer with `nil` layers skipped leaves S1's `Sales` and `Catalog`, which have no layer, unranked.
  Fault-injection: packages/gatehouse/lib/gatehouse/graph/ranks.ex -- dropped the contexts with no layer before ranking (`Enum.reject(fn {layer, _} -> layer == nil end)`)
  Caught-by: packages/gatehouse/test/gatehouse/graph_seed_ranks_test.exs -- "a context ranks above the one it names, and the ranks pass the check"

## 2. Flag

- [x] 2.1 Add `--seed-ranks` to `mix gatehouse.graph`, printing each proposed rank as a `rank:` line to paste and each breaking edge, writing no file; verify `verification/FR-997/S1`, `S2` and `S3` end to end over fixture projects; oracle: the contexts file is byte for byte unchanged after the run.
  Fault-injection: packages/gatehouse/lib/mix/tasks/gatehouse.graph.ex -- made `--seed-ranks` append a line to the contexts file after printing
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_graph_seed_ranks_test.exs -- "an acyclic graph prints a rank line per context and no breaking edge"
- [x] 2.2 {person: person/001-run-mix-gatehouse-graph-seed-ranks.md} Run `mix gatehouse.graph --seed-ranks` in axonn and reelsberry and paste the ranks the owner accepts; verify `mix gatehouse.graph --check` passes in both. {no-behavior: moved to adopt-finished-platform-changes-in-the-products}
  Deferred: attended; runs in the Axonn and Reelsberry products.

## 3. Install

- [x] 3.1 On a fresh project, make `mix gatehouse.install` write `graph: [root: "lib/<app>", namespace: <App>]` and `:graph` in the `precommit` list; verify `verification/FR-998/S1`.
  Fault-injection: packages/gatehouse/lib/mix/tasks/gatehouse.install.ex -- dropped `++ [:graph]` from the written `precommit` list
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_install_project_test.exs -- "a new product gets a graph section and a graph step on precommit"

## 4. Gates

- [x] 4.1 Run `mix precommit` and `openspec validate seed-a-products-context-ranks --strict`. {no-behavior: gate and validate runs; no logic}
