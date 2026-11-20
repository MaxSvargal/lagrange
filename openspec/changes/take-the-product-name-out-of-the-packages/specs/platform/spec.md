## ADDED Requirements

### Requirement: `platform/FR-274` — a wire name a package writes carries the platform's or the product's name

A name a package writes into a queued job, a cluster message, a response
header or a design document SHALL be the platform's (`lagrange`) or come
from the product's configuration. Where a job, node or route written under
the old name can still be read, the reader SHALL accept the old name too
until the rename window ends.

#### Scenario: a queued job keeps its owner across the rename {#platform/FR-274/S1}
- **WHEN** a job is inserted under a test owner, and a second job already queued carries the old `axonn_owner` meta key
- **THEN** the new job carries `lagrange_owner`, and both jobs are attributed to their owners

#### Scenario: a draining node hears an old sibling {#platform/FR-274/S2}
- **WHEN** a sibling broadcasts a drain on the old topic
- **THEN** the drain hears it as it hears one on `lagrange:drain`

#### Scenario: the canvas marks take the product's prefix {#platform/FR-274/S3}
- **WHEN** a design is folded with no prefix configured, and again with `data-acme` configured
- **THEN** the first carries `data-lagrange-element` and `data-lagrange-theme` marks and the second `data-acme-element` and `data-acme-theme` marks, and an element already carrying the configured `-element` attribute keeps its identity

#### Scenario: a refused egress names the platform {#platform/FR-274/S4}
- **WHEN** the egress proxy refuses a request to a private address
- **THEN** the answer carries `x-lagrange-refused` and no `axonn` header

#### Scenario: a failed upstream is marked with the platform's header {#platform/FR-274/S5}
- **WHEN** the platform writes the edge route for a slot
- **THEN** the route marks a failed upstream with `X-Lagrange-Upstream-Failed`
