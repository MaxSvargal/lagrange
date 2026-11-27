## ADDED Requirements

### Requirement: `coding-loop/FR-1581` - the opening reads the openspec tree once

`Gatehouse.OpenSpec.Roadmap.build/3` SHALL accept a `tree:` option holding an already loaded tree and SHALL then not load the tree itself. The loop's `Opening.build` SHALL load the tree once and pass it to every helper and to `Roadmap.build`.

#### Scenario: a passed tree is not loaded again {#coding-loop/FR-1581/S1}
- **GIVEN** a fixture root and a tree loaded from it, then the fixture's change directories removed
- **WHEN** `Roadmap.build(root, settings, tree: tree)` runs
- **THEN** its rows are those of the loaded tree and no change directory is read

#### Scenario: no option, same result {#coding-loop/FR-1581/S2}
- **GIVEN** a fixture root
- **WHEN** `Roadmap.build(root)` and `Roadmap.build(root, settings, tree: Tree.load(root, settings))` run
- **THEN** the two roadmaps are equal

#### Scenario: one opening loads the tree once {#coding-loop/FR-1581/S3}
- **GIVEN** a fixture root with 30 changes and a counter on `Tree.load`
- **WHEN** `Opening.build` runs
- **THEN** the counter reads 1
