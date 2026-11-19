## Decisions

### D1. The two env rows record reads main already has

`packages/lagrange_kernel/surface.baseline` row `env lib/lagrange/platform_kernel.ex` goes from 2 to 3 for the mailer boot check (9a97ffdad), and `packages/lagrange_test_kit/surface.baseline` row `env lib/lagrange_test_kit.ex` goes from 4 to 7 for the roles and project reads of `LagrangeTestKit.start/1` (dfd5477b1, 551634312, 45d892d80). Those commits landed without moving the rows; the baselines rewritten for the public tier tags (19f3c25d6) record them. No new read is added.
