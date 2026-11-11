## REMOVED Requirements

### Requirement: `testing/FR-1013` — every declared screen action is tested without a hand-written test

**Reason**: The `:screen` kind derives its checks from `LagrangeWeb.Screen`,
which this change deletes. No product declares a screen, so the kind has
nothing to check.

**Migration**: None. A product that writes its own record pages tests
their actions with its own tests or its own surface kind.
