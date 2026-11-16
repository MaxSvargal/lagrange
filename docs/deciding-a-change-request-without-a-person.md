# Deciding a change request without a person

A product change sometimes needs more than its approved contract names.
It files a spec change request (SCR) under `openspec/changes/<id>/scr/`.
This page maps how such a request is decided and how a product feature
becomes a platform one.

## The chain

    classification -> rule -> trailer -> metric

1. Classification. `Gatehouse.OpenSpec.ScrDelta.classify/3`
   (`verification/FR-1190`) reads the SCR, the proposed contract and the
   tree, and returns `generic-extension`, `person-only` or `ordinary`.
   `generic-extension` means the request only adds resources the platform
   provides or a change in `depends_on` declares. `person-only` means it
   touches money, tenant isolation rules, security or data loss, removes
   or reshapes a resource, or is `Blast-radius: critical`. A doubt is
   `ordinary`.
2. Rule. An `openspec: [approval_rules:]` entry with `covers: scr`
   (`verification/FR-1108` table, `verification/FR-1191`) lets the
   orchestrator accept a `generic-extension` request. A rule starts in
   `shadow`; a person turns it `on`, and the holds of `coding-loop/FR-029`
   stop it. `person-only` and `ordinary` requests are never covered and
   stay in the person queue.
3. Trailer. The acceptance writes `## Delta` (`Classification:`, `Rule:`,
   `Evidence:`) and `## Decision` into the SCR file, and its commit carries
   `Approved-By: orchestrator` and `Approval-Rule: scr/generic-extension`,
   the same trailers `mix gatehouse.openspec.approve` writes.
4. Metric. `Metrics.Outcomes` counts `scr_by_rule` ("person stops
   avoided") and `scr_to_person` (`verification/FR-1192`).

## Marking a feature generic

A product marks a capability it builds with `generic: [<name>]` in the
change's `.openspec.yaml`. A second product that wants it lists
`wants: [<name>]` in its own change's `.openspec.yaml`, or uses it in its
contract `requires:`. When the artifacts also hold no word from the
product's glossary, the loop drafts a platform change that moves the
capability into a Lagrange package and adds it to the product change's
`depends_on` (`coding-loop/FR-323`). The draft is approved like any other;
the product lane never edits a platform package.
