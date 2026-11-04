## Why

The sandbox gateway leaked one descriptor per forwarded connection, ran out at its soft limit, and refused every forward for a quarter of an hour. Nothing alerted. ex_sandbox 85ac91c, taken at 12c6dfb6, closes the descriptor when a forward ends normally. It left a killed forward leaking, a resolver that spun at the limit, no headroom check, and three host defects found on the way. A product that restates the platform's ex_sandbox pin also made the fix hard to take.

## What Changes

- A forward killed mid-way closes its adopted descriptor. The egress resolver backs off when it runs out of descriptors, as the accept loop already does. Both landed in ex_sandbox 827dbad, and Lagrange takes that ref.
- The descriptor headroom check and its alert are `deployment/FR-213`, in the change `watch-the-gateways-descriptors` on `lane/gw-headroom`. This change does not specify them, and its release steps read them.
- The gateway host's ruleset accepts loopback ahead of the conntrack rules, as the product ruleset already does.
- Each release slot runs with a soft descriptor limit of 65536 instead of systemd's 1024.
- A converge removes epmd registrations whose node is not running, and keeps the live ones.
- A product does not manage the platform's dependencies. Its gate refuses a restated platform git, path or override dependency, and `mix lagrange.upgrade` reports one before it moves the pin. The wider rule, that a product reaches ex_sandbox and ash_sandbox only through Lagrange's API, is the change `encapsulate-the-sandbox-libraries` on `lane/encapsulate-sandbox`.
- Four recorded answers. The ex_sandbox isolation suite's 45 failures are shown to be environmental or are fixed. The rise in the leak rate is explained. Whether ex_sandbox's `sandbox-gateway` branch merges into its `main` is decided. The release that carries all of this is verified on the host.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-214` to `deployment/FR-217`.
- `platform`: none. The dependency rule is `platform/FR-105`, stated and graded by the change `forbid-restating-lagrange-deps`.

## Non-Goals

- Any change to the deploy soak. The release waits for the current soak to end and changes nothing about it.
- Reelsberry hosting. Reelsberry gains the dependency rule and the slot limit through its pin, and nothing else.
- An ex_sandbox 1.10 release on hex. It would let the platform drop its git override, and it is a follow-up.
- Descriptor headroom for the release slots. `deployment/FR-213` counts the units an extension names, which is the gateway today.
- The descriptor headroom check and alert. `watch-the-gateways-descriptors` states them.
- Encapsulating the sandbox libraries. Products calling Lagrange's API only, product tests that leave the platform and its libraries alone, and a sandbox probe the platform owns are `encapsulate-the-sandbox-libraries`.

## Impact

- ex_sandbox's egress acceptor and adopted socket handling, landed at 827dbad and taken by a Lagrange pin bump.
- The `gateway` role's `files/nftables.conf` in `lagrange_hosting`.
- `product@.service.j2` and the epmd tasks of the `platform` role in `lagrange_host`.
- A product gate check in `lagrange_kernel` and the preflight of `mix lagrange.upgrade` in `lagrange_gen`.
- Axonn's and Reelsberry's `mix.exs` files lose their ex_sandbox and muontrap lines on their own branches.

## Consumers

- Reelsberry's `apps/reelsberry/mix.exs` restates ex_sandbox at another ref with `override: true`, and muontrap by path with `override: true`. A pin bump over these lines fails with "Dependencies have diverged".
- Axonn runs the gateway on the shared host and restates the same two dependencies in `apps/axonn/mix.exs`. Its gateway is the unit the release steps restart and read.

Cost: one product gate check, one preflight in the upgrade task, one unit line, one converge task, and a rule order fix in one file.
Escape hatch: a product that needs a different dependency ref changes the platform's declaration.
