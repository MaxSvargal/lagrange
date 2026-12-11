## Context

See proposal.md, Why. Read on RESHER `main`: `ResherGates.UiReachability.check/1` takes every input as an argument (bytecode, domains, routers, navigation paths, tasks, rows, the base's rows, change ids); `mix resher.ui.reachability` gathers them. Read on Lagrange `main`: `Gatehouse.SourceRules.run/1` runs the rule modules of `source_rules: [modules:]` in the product's VM after `:compile`; `Gatehouse.Brief` already reads a product's Ash domains through `@compile {:no_warn_undefined, ...}`, since gatehouse depends on Ash only in its tests.

## Practices

- **One source of truth.** The check lives once, in gatehouse; the product keeps only data (its rows) and its settings. RESHER's copy goes when it adopts the rule.
- **Derive over declare.** What a derived screen reaches is read from its UI declaration, never listed again. A module compiled from `test/` is not product code, read from its bytecode's file, not from a `ResherTest.*` name.
- **Remove over toggle.** The rule has no on/off flag: the section's presence turns it on, its absence leaves it silent. The baseline file and the two ceilings are not ported; `debt_added` already holds the line.
- **Hermetic tests.** The test compiles a fixture product (an Ash domain, a Spark section shaped like `ash_sdui`'s, LiveViews, a router, a task) with `Code.compile_string/2` and reads its own bytecode: no product, no `ash_sdui`, no Phoenix, no database.

## Decisions

- D1. The mechanism is a source rule, not a step or a new point. `source_rules: [modules: [Gatehouse.SourceRules.UiReachability]]` plus `source_rules: [ui_reachability: [routers: [...], ...]]` is the whole product side. The rule runs in the `source_rules` step, after `:compile`, so the app's bytecode and its loaded domains are there.
- D2. Gatehouse names no web library at compile time. Routes come from `router.__routes__/0` (what `Phoenix.Router.routes/1` returns), a path matches a route by segments (`:param` one, `*glob` the rest, the first GET route wins, as the router dispatches); Ash, Spark, Reactor, AshOban and AshJsonApi are called only when loaded, under `no_warn_undefined`.
- D3. A UI declaration is read through Spark (`get_entities/2`, `get_opt/4` on `[:sdui]`) by its entities' fields, not by `ash_sdui` struct names, so an entity `ash_sdui` adds later with `target: {:ash_action, a}` (such as a `ui_bulk_action`) is counted without a platform change. Only actions the resource has count.
- D4. A reached literal of a UI declaration reaches all the actions it targets, whatever view a screen mounts: a declaration is the resource's UI, and splitting it by view would mirror `ash_sdui`'s runtime inside the gate. An inline declaration is its resource module, so any screen that names the resource reaches them too.
- D5. A derived screen is a LiveView whose `mount/3` names a UI declaration, what `use AshSDUI.LiveResource` compiles to. Its route counts as reached, as the owner's rule wants a screen derived from a resource to be reachable by construction.
- D6. The rows keep RESHER's format and kinds byte for byte, so the product's 25 files move unchanged. A task target is `task Module` or `task Module.function`; `release:` names the module whose public functions are tasks.
- D7. Findings carry the file and line the source rule step prints: a row's file and line, an action's resource file, a route's router file, else the exemptions directory. A new non-debt row is a `report: true` finding: printed, not failing.

## Risks

- The walk reads every beam of the app on every `source_rules` run; on RESHER's tree that was a prepush cost. If the step's time grows past its budget, the follow-up is a cache keyed by the ebin's digests, not a toggle.
- RESHER's 130 baselined findings would fail its precommit once it adopts the rule; it lists each as a `debt` row with its change first (or the derived reach clears them).
