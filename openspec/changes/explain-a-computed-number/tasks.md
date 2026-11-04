## 1. Extraction gate

- [ ] 1.1 Before any task below, confirm that RESHER's own explain module runs the shape this change records on at least one register balance, and that the owner has ended the incubating period by naming the package the code lands in (this plan assumes `lagrange_resource`) and replacing `one (incubating)` in proposal.md's Consumers with the consumers it then has; verify `mix openspec.check` passes its consumers step for this change; oracle: a tasks.md or proposal that names a package's `lib` path while the section still reads `one (incubating)` fails that step (`verification/FR-058/S3`).

## 2. Provenance

- [ ] 2.1 Add the `provenance` section to the explain extension: `author`, `time` and `origin` naming an attribute or, for `origin`, a `belongs_to` relationship of the source resource, with a verifier that rejects a name the resource lacks; add the verifier on the explaining resource that fails naming the value and the source resource when an `explain` reads a source declaring none of the three; verify `platform/FR-110/S2`; oracle: a verifier that checks the source uses the explain extension but not that its `provenance` names at least one of the three compiles S2's aggregate.

## 3. Explanations

- [ ] 3.1 Add the `explanations` section with one `explain` entity naming an aggregate or a calculation of the resource (Spark cannot add an option to Ash's own `aggregate` and `calculate` entities); for an aggregate, build the source query from its `relationship_path`, `join_filters` and `filter`, through its `read_action` when it names one, and refuse at compile time an aggregate with `related?: false`; for a calculation, require a module answering `source(record, context) :: Ash.Query.t()` and `fold(rows) :: term()`; add the read function that runs the source query for one record with the actor and tenant and returns each row with its author, time and origin reference; verify `platform/FR-131/S1` and `platform/FR-110/S1`; oracle: building the query from the relationship path without the aggregate's `filter` returns S1's unposted movements, and returning the origin's foreign key instead of a reference to the record fails S1 of `FR-110`.
- [ ] 3.2 Count the source rows the actor's policies hide: the same source query counted with `authorize?: false` inside the actor's tenant, minus the rows returned, both reads in one transaction where the data layer has one; return the count with no attribute of a hidden row; verify `platform/FR-111/S1`; oracle: counting with `authorize?: false` and no tenant counts another tenant's movements, and returning the unauthorized rows with fields nulled leaks their number and keys.

## 4. Derived test

- [ ] 4.1 Add the explain kit `Lagrange.Resource.Test.Explain` beside `Lagrange.Resource.Test.Transitions` in the package's test support: per `explain`, a `stream_data` property that writes generated source rows, reads the value and its explanation as an actor who may read every row, and asserts that the fold of the returned rows (a sum, count, min, max or list per aggregate kind, the declared `fold/1` for a calculation) equals the value, failing with the value's name and the difference; verify `testing/FR-1014/S1`; oracle: a kit that reads the value a second time instead of folding the returned rows passes S1's calculation whose source query returns unposted rows.

## 5. Gates

- [ ] 5.1 Run `mix precommit` and `openspec validate explain-a-computed-number --strict`.
