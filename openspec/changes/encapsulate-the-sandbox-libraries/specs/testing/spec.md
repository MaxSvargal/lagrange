## ADDED Requirements

### Requirement: `testing/FR-1030` — a product's tests take the sandbox from the kit

A product test that needs a sandbox mechanism SHALL install the hosting test
kit's double (`testing/FR-311`) and SHALL build a sandbox through the kit; a
product SHALL define no mechanism of its own. A test of a sandbox library's
behaviour SHALL live with the library or the platform, never with a product.

#### Scenario: a mechanism defined in a product test is refused {#testing/FR-1030/S1}

- **WHEN** a product test module declares itself a sandbox mechanism
- **THEN** the product's `precommit` refuses it naming the file and line

#### Scenario: a test builds a sandbox through the kit {#testing/FR-1030/S2}

- **WHEN** a test asks the kit for a sandbox with the limits and context it names
- **THEN** the double provisions and starts it, and reports it running
