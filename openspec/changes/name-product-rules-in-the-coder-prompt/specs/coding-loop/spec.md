## ADDED Requirements

### Requirement: `coding-loop/FR-2179` - the coder prompt names the product's rules

A product MAY list rules under `loop: [coder_rules: [{name, fix}]]`. The coder's system prompt SHALL append each rule as a line `- <name>: <fix>` after the platform's `source_rules` list, in the listed order, built once per loop start, so every coder session of the product starts with the same prefix. The configuration SHALL refuse a list of more than 30 rules, a rule whose fix is longer than 200 characters, or an entry that is not a pair of strings, naming the entry.

#### Scenario: product rules reach the prompt {#coding-loop/FR-2179/S1}
- **GIVEN** `loop: [coder_rules: [{"kit_case", "a new test file uses LagrangeTestKit.DataCase"}]]`
- **WHEN** two coder sessions start
- **THEN** both system prompts hold the line `- kit_case: a new test file uses LagrangeTestKit.DataCase` after `raw_ecto`, and the two prompts are equal

#### Scenario: a malformed list is refused {#coding-loop/FR-2179/S2}
- **GIVEN** `loop: [coder_rules: [{"kit_case", 7}]]`
- **WHEN** the loop's configuration loads
- **THEN** it is refused naming `kit_case`
