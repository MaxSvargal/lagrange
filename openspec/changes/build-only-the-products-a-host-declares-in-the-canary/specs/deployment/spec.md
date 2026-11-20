## ADDED Requirements

### Requirement: `deployment/FR-413` - a loop host declares the canary products it builds

The `loop_host` role MAY take `lagrange_loop_canary_products`, a list of product names, and SHALL write it into each account's `prepush.env` as `PREPUSH_CANARY_PRODUCTS`, comma-joined; `lagrange-prepush` SHALL set `LAGRANGE_CANARY_PRODUCTS` from it for the run. The loop rows check SHALL refuse, naming the variable, a value that is not a list of names. The role SHALL NOT write the line, and `lagrange-prepush` SHALL NOT set the variable, when the list is not declared, so the canary builds every product (`testing/FR-1300`). A declared empty list builds only in-repo products. The role stores no source address and no credential for a product.

#### Scenario: the list reaches the run {#deployment/FR-413/S1}
- **GIVEN** `lagrange_loop_canary_products: [reelsberry]`
- **WHEN** the role renders `prepush.env` and a prepush unit starts
- **THEN** the file holds `PREPUSH_CANARY_PRODUCTS=reelsberry` and the stub `mix` sees `LAGRANGE_CANARY_PRODUCTS=reelsberry`

#### Scenario: no declaration, no variable {#deployment/FR-413/S2}
- **GIVEN** `lagrange_loop_canary_products` is not set
- **WHEN** the role renders `prepush.env` and a prepush unit starts
- **THEN** the file holds no `PREPUSH_CANARY_PRODUCTS` line and the stub sees no `LAGRANGE_CANARY_PRODUCTS`

#### Scenario: a list that is not names is refused {#deployment/FR-413/S3}
- **GIVEN** `lagrange_loop_canary_products: "reelsberry"`
- **WHEN** the loop rows check runs
- **THEN** it refuses naming `lagrange_loop_canary_products`
