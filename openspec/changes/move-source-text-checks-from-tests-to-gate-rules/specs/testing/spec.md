## ADDED Requirements

### Requirement: `testing/FR-1624` - a test that lists the tree runs when a source or test file is added, removed or renamed

`Gatehouse.Tests.Closure` SHALL count a test file as a tree walker when it declares `@moduletag closure: :tree` or holds a line where a listing call (`Path.wildcard`, `File.ls`, `ls-files`, `SourceRules.files` or `SourceRules.listed`) stands beside a path into the project (`__DIR__`, `@root`, `File.cwd!` or a literal starting with `packages/`, `lib/`, `test/`, `ops/`, `openspec/`, `config/`, `priv/` or `docs/`). A tree walker's key SHALL hold one entry digesting the paths of every source and test file, in both closure modes. `mix gatehouse.affected --since REF` and `--since-base` SHALL select every tree walker, with the cause `added or removed: PATH`, when the diff from the ref adds or removes a source or test file, a rename counting as both, or the working tree holds an untracked one. An edit that adds or removes no such file SHALL select a walker only as its closure already does.

#### Scenario: an added test file selects the walker {#testing/FR-1624/S1}
- **GIVEN** a fixture project committed with a source, a plain test and a test that lists `Path.wildcard(Path.join(__DIR__, "**/*_test.exs"))`, and a new untracked test file
- **WHEN** `Affected.since(graph, "HEAD")` runs in the module and the node closure modes
- **THEN** both select the walker with the cause `added or removed: test/fx/b_test.exs`, and neither selects the plain test

#### Scenario: a rename selects it, an edit does not {#testing/FR-1624/S2}
- **GIVEN** the fixture project of S1 with the plain test renamed by `git mv`, then renamed back and edited
- **WHEN** the selection runs after each step in both modes
- **THEN** the rename selects the walker and the edit does not

#### Scenario: an added test file moves the walker's key {#testing/FR-1624/S3}
- **GIVEN** a recorded pass under the walker's key in both modes
- **WHEN** the plain test is edited, then a test file is added
- **THEN** the walker keeps its pass after the edit and has none after the addition

### Requirement: `testing/FR-1625` - a check of source text is a declared row of the source rules step, run on every gate

A check that holds when the tree's text matches a pattern SHALL be a row of the file `source_rules: [declared:]` in `.gatehouse.exs` names, run by `Gatehouse.SourceRules.Declared` inside the `:source_rules` step, which lists the tree once for all its rules. A row SHALL take `in:` globs, a `match:` regex whose first matching line in a file is the finding, `only:` the files that may match, `exact: true` naming an allowed file that no longer matches, `when:` and `unless:` regexes over the whole file, `code: true` for code lines only, `all: true` to scan past the section's `exclude:`, and a `message:` that cites the requirement the check keeps. In Lagrange the `:source_rules` step SHALL declare `tree:` instead of `paths:`, so every precommit and prepush, and every gate a hotfix runs them in, runs it whatever the diff. A test that checked such a pattern by reading the tree SHALL become a fixture test of its row and read no tree path.

#### Scenario: the loop's async rule is two rows over fixture files {#testing/FR-1625/S1}
- **GIVEN** the rows `async_modules_alone` and `async_modules_shared` of `ops/declared_rules.exs` and a fixture `packages/lagrange_loop/test/x_test.exs`
- **WHEN** the fixture is `async: false` with no node-wide call, then `async: true` calling `File.cd!`
- **THEN** each row names the file at line 2, and the other forms pass

#### Scenario: a row's keys and the step's file {#testing/FR-1625/S2}
- **GIVEN** fixture files matching and missing a row's pattern, an `only:` file, a file whose match sits in its moduledoc and comments, and a fixture `.gatehouse.exs` naming a rows file
- **WHEN** `Declared.row/2` and `Gatehouse.SourceRules.findings/4` run over them
- **THEN** only the stray match is named at its first line, `exact: true` names the allowed file that stopped matching, `when:`, `unless:` and `code: true` judge as stated, and the step runs the rows of the named file

### Requirement: `testing/FR-1626` - a product gets declared rows under the product preset

`lagrange_test_kit` SHALL list `Gatehouse.SourceRules.Declared` among the rule modules it ships (`:gatehouse_source_rules`), so a product under `gates: [preset: :product]` runs the rows of its own `source_rules: [declared:]` file with no module of its own.

#### Scenario: a product's row fails its gate {#testing/FR-1626/S1}
- **GIVEN** a fixture product under the product preset whose rows file forbids `Repo.` outside one seam file, and a module calling it elsewhere
- **WHEN** the preset's modules run
- **THEN** `Declared` is among them and its finding names the module at line 2 with the row's message
