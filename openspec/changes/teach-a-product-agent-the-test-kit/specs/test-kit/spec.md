## ADDED Requirements

### Requirement: `testing/FR-1566` - the plugin teaches an agent the test kit

The gatehouse plugin SHALL ship a skill `lagrange-test-kit` under
`priv/claude_plugin/skills/`. Its description SHALL name the phrases "write
a test", "derived suite" and "replace a hand test". Its body SHALL hold one
section for each of: the declarations the derived suites read, each derived
suite and what it proves, the helpers, the locks and ceilings, replacing a
hand test by a derived key, and running the derived suites focused. It SHALL
point at the usage rules of each kit package for a rule's full text instead
of restating it, SHALL stay under 300 lines, in English, and SHALL name no
path of one repository. Every module it names SHALL be defined in a
package's `lib/` or `test_kit/`.

#### Scenario: the skill ships with its six sections {#testing/FR-1566/S1}
- **GIVEN** the plugin's skills directory
- **WHEN** the skill checks run over `lagrange-test-kit`
- **THEN** its frontmatter names it and the three phrases, each of the six section headings is present and each section names at least one `usage-rules` file, it is under 300 lines, holds no Cyrillic, and every module it names is defined in a package

#### Scenario: a module the kits do not define fails {#testing/FR-1566/S2}
- **GIVEN** a copy of the skill that names `Lagrange.Examples.Nowhere`
- **WHEN** the skill checks run over the copy
- **THEN** they fail naming `lagrange-test-kit` and `Lagrange.Examples.Nowhere`

### Requirement: `testing/FR-1567` - every public kit function is named in a usage rule

A `source_rules` rule `kit_usage_rules` SHALL read each kit's public
functions: the `fun` and `macro` lines of every `packages/*/test_kit.snapshot`,
and those lines of `packages/lagrange_test_kit/api.snapshot` whose module is
in `LagrangeTestKit.surface/0` or has `tier: :public`. Each SHALL be named
in a `usage-rules.md` or a file under `usage-rules/` of its own package: as
`Module.function`, as the module's last segment and the function, or as the
function in a rule line that names the module. A function not named SHALL
be a finding naming the package, the module, the function and arity, and the
usage-rules file to name it in. A function of a module of `tier: :internal`
SHALL NOT be read.

#### Scenario: a new public function with no rule is named {#testing/FR-1567/S1}
- **GIVEN** a fixture package whose `test_kit.snapshot` lists `fun Kit.Probe.check/1` and whose usage rules name no `check`
- **WHEN** the rule runs
- **THEN** one finding names the package, `Kit.Probe.check/1` and the package's `usage-rules.md`

#### Scenario: a function named by its last segment passes {#testing/FR-1567/S2}
- **GIVEN** the same package whose usage rules hold "`Probe.check/1` checks one row"
- **WHEN** the rule runs
- **THEN** there is no finding

#### Scenario: an internal module is not read {#testing/FR-1567/S3}
- **GIVEN** `packages/lagrange_test_kit/api.snapshot` lines of a module outside `LagrangeTestKit.surface/0` whose moduledoc is `tier: :internal`
- **WHEN** the rule runs
- **THEN** none of its functions is a finding
