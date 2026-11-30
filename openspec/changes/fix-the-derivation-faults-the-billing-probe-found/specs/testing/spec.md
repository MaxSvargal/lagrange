## ADDED Requirements

### Requirement: `testing/FR-1641` - a laws module names each resource no kit covers

`use LagrangeTestKit.Laws, domains: [...]` SHALL define, for each resource of the domains that no kit's law covers, one test tagged with the resource's subject key and skipped with a reason that names the resource and each extension it uses that the kits check of `testing/FR-1267` names as uncovered. When no resource of the domains has a law, the module SHALL instead define one test that fails, naming the domains and those extensions. A resource with at least one law SHALL run its laws as `testing/FR-1267` says, and the module SHALL NOT plan zero tests without saying so.

#### Scenario: an uncovered resource is skipped with its reason {#testing/FR-1641/S1}
- **GIVEN** a fixture domain with `Entry`, which a fixture kit covers, and `Memo`, which uses only a fixture extension no kit covers
- **WHEN** a module with `use LagrangeTestKit.Laws` over that domain runs
- **THEN** `Entry`'s laws run under their subject keys, and one test tagged `Memo`'s subject key is skipped with a reason naming `Memo` and the extension

#### Scenario: a module with no law at all fails {#testing/FR-1641/S2}
- **GIVEN** a fixture domain whose only resource is `Memo` of S1
- **WHEN** a module with `use LagrangeTestKit.Laws` over that domain runs
- **THEN** it holds exactly one test, and that test fails naming the domain and the uncovered extension
