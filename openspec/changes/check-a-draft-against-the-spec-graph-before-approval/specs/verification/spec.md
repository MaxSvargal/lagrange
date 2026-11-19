## ADDED Requirements

### Requirement: `verification/FR-1343` - one graph check reports a draft's conflicts with the spec graph

`mix gatehouse.openspec.graph_check CHANGE` SHALL read the change against the
living specs and every open change at the current base, and report each
finding with its kind, the requirement or change ids it names, and whether it
blocks approval. Its kinds SHALL be: `overlap`, a requirement another open
change also edits with no order between them (`verification/FR-1137`);
`stale_delta`, a MODIFIED or REMOVED requirement whose living text changed
after the commit that last edited the delta; `dangling`, a cited id that
resolves to no living or open requirement; `dependency`, an unbacked or
missing edge, a cycle, or a chain over its ceiling (`verification/FR-1294`,
`verification/FR-1012`, `verification/FR-1295`); and `guard`, a change that
modifies a guard (`verification/FR-1188`). `--json` SHALL print the same
findings as one JSON document. It SHALL exit 0 when no finding blocks and 1
otherwise.

#### Scenario: an unordered overlap and a stale delta block {#verification/FR-1343/S1}
- **GIVEN** draft `d` that MODIFIES `coding-loop/FR-155`, an approved change `e` that also MODIFIES it with no `depends_on` between them, and a landed change that edited `FR-155`'s living text after `d`'s delta was written
- **WHEN** `mix gatehouse.openspec.graph_check d` runs
- **THEN** it reports one blocking `overlap` naming `d`, `e` and `coding-loop/FR-155`, one blocking `stale_delta` naming `coding-loop/FR-155` and the landing commit, and exits 1

#### Scenario: a clean draft {#verification/FR-1343/S2}
- **GIVEN** draft `f` that ADDS one requirement citing only living ids, with backed dependencies under the ceiling
- **WHEN** the graph check runs on `f` with `--json`
- **THEN** it prints a document with no findings and exits 0

### Requirement: `verification/FR-1344` - candidate contradictions are found by shared terms and judged once

The graph check SHALL pair each requirement the change adds or modifies with
each living or open requirement that names the same command, setting key,
event or outcome, or that `verification/FR-1306` ranks among its top 5 by
shared words. A model SHALL judge each pair once as `contradicts`,
`consistent` or `unsure`, quoting the sentence of each side it rests on; the
judgment SHALL be cached by the hash of both texts. `contradicts` SHALL block;
`unsure` SHALL be reported and SHALL not block a person's approval. Without a
model, each pair SHALL be reported `unjudged`, which blocks only an automatic
approval.

#### Scenario: a contradiction between a commit gate in the background and a commit that is the gate {#verification/FR-1344/S1}
- **GIVEN** a requirement that says the commit gate runs beside the agent after the commit, an open change's requirement that says the commit hook runs the gate before the commit exists, and a model that judges them `contradicts`
- **WHEN** the graph check runs on the open change
- **THEN** it reports one blocking `contradiction` naming both ids and quoting one sentence of each

#### Scenario: a judged pair is not asked again {#verification/FR-1344/S2}
- **GIVEN** the pair of S1 judged once
- **WHEN** the graph check runs again with both texts unchanged
- **THEN** the model is not asked and the same finding is reported

### Requirement: `verification/FR-1345` - a draft is checked for the side of the platform line it belongs on

In a product repository, the graph check SHALL report a blocking `generic`
finding for a requirement of the change that names a module, task or setting
of the platform's namespaces (`Lagrange.`, `Gatehouse.`, `mix lagrange.`,
`mix gatehouse.`) or edits a capability the platform's specs own, and SHALL
recommend an intake branch in the platform for that part. In the platform
repository, it SHALL report a blocking `product` finding for a requirement
that names a product listed in its settings.

#### Scenario: a product draft that adds a platform task {#verification/FR-1345/S1}
- **GIVEN** a product repository whose draft `p` adds a requirement for a new `mix gatehouse.` task, and another requirement on the product's own stock document
- **WHEN** the graph check runs on `p`
- **THEN** it reports one blocking `generic` finding on the first requirement with the recommended intake branch name, and none on the second

#### Scenario: a platform draft that names a product {#verification/FR-1345/S2}
- **GIVEN** the platform repository with `shop` in its product list, and a draft whose requirement names `shop`
- **WHEN** the graph check runs
- **THEN** it reports one blocking `product` finding naming the requirement

### Requirement: `verification/FR-1346` - a partly blocked draft is split into the part that can go now and the part that waits

When blocking findings name only some of a change's requirements, the graph
check SHALL print a split: part A holds the requirements no finding names and
no named requirement cites, with the tasks that cite only them; part B holds
the rest, depends on A and on each change a finding names. A task citing no
requirement SHALL go to both. `--write-split` SHALL write A and B as two draft
changes in place of the original, keeping every requirement and scenario id,
and SHALL write nothing when a part would be empty.

#### Scenario: a split keeps ids and orders the blocked part {#verification/FR-1346/S1}
- **GIVEN** draft `s` with requirements `r1` and `r2`, a blocking `overlap` on `r2` with change `e`, and tasks 1.1 citing `r1`, 1.2 citing `r2` and 2.1 citing none
- **WHEN** `mix gatehouse.openspec.graph_check s --write-split` runs
- **THEN** draft `s-a` holds `r1`, tasks 1.1 and 2.1, and draft `s-b` holds `r2`, tasks 1.2 and 2.1 and `depends_on: [s-a, e]`, both ids unchanged, and `s` is gone

#### Scenario: no split when every requirement is blocked {#verification/FR-1346/S2}
- **GIVEN** a draft whose every requirement has a blocking finding
- **WHEN** the graph check runs with `--write-split`
- **THEN** it reports the findings, says no part can go now, and writes nothing
