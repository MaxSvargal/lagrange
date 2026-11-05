## Context

`LagrangeWebKit.SecurityHeaders` is a plug a product's endpoint puts ahead
of its router. `LagrangeWebKit.Origin.same_origin?/2` is the MFA a socket
passes as `check_origin`. `LagrangeWeb.InternalEndpoint` carries only the
`ask` route the TLS proxy calls mid-handshake, with no credential, and
`InternalEndpoint.Guard.verify!/1` refuses a non-loopback bind. The first
two are tested in `test/lagrange_web_kit/security_headers_test.exs` and
`origin_test.exs`; the guard has no test.

## Goals / Non-Goals

Goals: state the three rules a client or an operator can observe, and link
each scenario to a test. Non-goals: change behaviour.

## Decisions

### D1. The rules sit in `web-shell`

The modules live in `lagrange_web_kit`, which the codemap maps to
`web-shell`. The certificate endpoint serves `hosting-routing`, but its
rule is about the web endpoint's bind, so it sits with the other edge
rules. Rejected: a new `web-edge` capability for three requirements.

### D2. The guard raises, and the rule says so

A non-loopback bind still works, so a warning would be read as success.
FR-420 states that start fails and names the address.

## Risks / Trade-offs

- The guard's test is new and may expose a gap. Mitigation: the task
  writes it first and an SCR follows if the code disagrees.

## Migration Plan

None.

## Open Questions

None.
