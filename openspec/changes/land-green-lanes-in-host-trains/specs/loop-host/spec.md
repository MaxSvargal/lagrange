## ADDED Requirements

### Requirement: `deployment/FR-443` - the mirror forwards main only at green

For a repository row with `forward:`, the mirror's forward of
`deployment/FR-303` SHALL push `refs/heads/main` to the forward URL only
when the mirror has no `green`, or its `main` and `green` name the same
commit after the push;
otherwise it SHALL forward every other head and tag as before, and write
`main held at SHA: green at G` to the forward log. After `lagrange-green`
moves `green`, it SHALL run the same forward, so a held `main` is
forwarded once `green` reaches it. The forward SHALL stay in the
background and SHALL never fail the push or the proof.

#### Scenario: an unproven main is held {#deployment/FR-443/S1}
- **GIVEN** a converged mirror whose row forwards to a local bare repository, with `green` at commit G
- **WHEN** `main` is pushed to a child of G with `green` unmoved, and a branch `lane/a` is pushed
- **THEN** the forward target holds `lane/a` and its `main` is not the child, and the forward log names `main held at` the child

#### Scenario: the proof forwards main {#deployment/FR-443/S2}
- **GIVEN** the held `main` of S1 and a stub prepush that passes
- **WHEN** `lagrange-green` proves the mirror's `main`
- **THEN** the mirror's `green` and the forward target's `main` and `green` all name the child
