## ADDED Requirements

### Requirement: `coding-loop/FR-323` - a generic capability is drafted into the platform

New: nothing moves a product capability into a package (the extension
contract is runtime extension points, and `promoted.tsv` promotes tests).
When a change marks a capability `generic:` in its `.openspec.yaml`, its artifacts hold no noun from the product glossary, and a second product uses it or lists it in `wants:`, the loop SHALL draft a platform change that moves the capability
into a Lagrange package and SHALL add that draft to the product change's
`depends_on`. The draft is a `status: draft` change like any other: the
loop SHALL NOT edit a platform package from the product's lane, and the
product task SHALL wait on the dependency. A capability with a product
noun, or with no second user or want, SHALL not be drafted.

#### Scenario: a second product wants it {#coding-loop/FR-323/S1}
- **GIVEN** a product change that builds a capability with no product noun, and a second product that lists it under `wants:`
- **WHEN** the promotion step runs
- **THEN** a draft platform change exists naming the capability, and the product change lists it in `depends_on`

#### Scenario: a product noun or a single user {#coding-loop/FR-323/S2}
- **GIVEN** a capability whose artifacts hold a product noun, and another with no second product
- **WHEN** the promotion step runs
- **THEN** it drafts nothing for either

#### Scenario: the lane stays in the product {#coding-loop/FR-323/S3}
- **GIVEN** a promotion draft was written
- **WHEN** the product lane's diff is checked
- **THEN** it holds no edit under a platform package, and its task is parked on the draft
