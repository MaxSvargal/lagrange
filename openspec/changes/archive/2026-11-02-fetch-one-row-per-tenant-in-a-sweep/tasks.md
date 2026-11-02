## 1. Listing

- [x] 1.1 Write `engine/FR-548/S1` and `S2` first and see them fail on the listing that loads every row
- [x] 1.2 Measure `DISTINCT ON`, `DISTINCT`, `EXISTS` and `LATERAL` on seeded rows and record the plans in `design.md`
- [x] 1.3 List tenants with a distinct `tenant_id` and no `after_action` hooks, as D1 says; verify `engine/FR-546/S1` and `engine/FR-548/S1` and `S2`
- [x] 1.4 Confirm `S2` fails when the listing keeps the hook
