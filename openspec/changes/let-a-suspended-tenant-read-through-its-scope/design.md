## Context

A scope today is the proof that a tenant is active: every constructor
re-reads the tenant and refuses any other state. RESHER keeps a suspended
company readable (its `tenancy/FR-006`), and products that charge for
service usually do the same so a customer can export before leaving.

## Goals / Non-Goals

**Goals:** a member of a suspended tenant reads through a scope that
keeps their actor and authorization, and cannot write through it.

**Non-Goals:** reads for provisioning or offboarding tenants, or a
change to what a caller gets without the option.

## Decisions

### D1. Opt in per call, not per product

The option sits on the constructor, so a product chooses per site: a
LiveView mount that only shows data passes `access: :read`, a form submit
does not. A product-wide setting would make every scope read-only or none.

### D2. The scope carries its access; the resource kernel refuses writes

`%Lagrange.Scope{}` gains `access`, and `Ash.Scope.ToOpts.get_context/1`
adds it beside `tenant_id`. `Lagrange.Resource` adds one global check on
create, update and destroy that refuses when the context says `:read`.
Refusing in the kernel, not in each product policy, means a product that
forgets a policy still cannot write through a read scope.

### D3. The refusal names the state

The error carries the tenant id and the state the scope was built for, so
RESHER can answer "company suspended" (`tenancy/FR-006/S1`) without a
second registry read.

## Risks / Trade-offs

- A read scope held across a resume stays read-only until it is rebuilt;
  every request and reconnect builds a fresh scope, so this lasts one
  request at most.
- A system site that wrote through `system_opts/1` is unaffected; it never
  holds a scope.
