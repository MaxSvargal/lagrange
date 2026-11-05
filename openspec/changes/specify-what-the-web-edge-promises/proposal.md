## Why

Task 3.2 of `specify-the-core-before-more-tooling` listed the web kit's
public modules that cite no `web-shell` requirement
(`../specify-the-core-before-more-tooling/residue/web-shell.md`). The first
group is what the web edge promises a client: the headers on every
response, the origin a socket accepts, and the loopback-only endpoint that
answers the TLS proxy's certificate question. Each is a small rule that
every product relies on and a stranger can probe, and none has a
requirement. It comes first because a gap here is a security hole, which
the product rule ranks above what a person sees.

## What Changes

- `web-shell/FR-418`: every response carries `nosniff` and the policy the
  endpoint answers for that request.
- `web-shell/FR-419`: a socket accepts only its endpoint's own origin.
- `web-shell/FR-420`: the certificate endpoint refuses to start beyond
  loopback.

Residue only: plug options and endpoint configuration stay in code.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-shell`: adds `web-shell/FR-418` to `web-shell/FR-420`.

## Impact

- `packages/lagrange_web_kit` tests: existing tests take `scenario:` tags;
  `InternalEndpoint.Guard` gains its first test.
- No `lib` change.

## Non-Goals

- The other web-shell groups in the residue list.
- Choosing a content security policy for a product: the policy is the
  product's, the rule is that it is asked per request.

## Consumers

- People reading the web-shell spec.
  Cost: none; the behaviour exists.
  Escape hatch: none needed.
- Products are not affected.
