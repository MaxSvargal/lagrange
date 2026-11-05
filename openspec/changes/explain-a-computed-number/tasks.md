## 1. Extraction gate

- [ ] 1.1 Before any task below, confirm that RESHER's own explain module runs the shape this change records on at least one register balance, and that the owner has ended the incubating period by naming the package the code lands in (this plan assumes `lagrange_resource`) and replacing `one (incubating)` in proposal.md's Consumers with the consumers it then has; verify `mix openspec.check` passes its consumers step for this change; oracle: a tasks.md or proposal that names a package's `lib` path while the section still reads `one (incubating)` fails that step (`verification/FR-058/S3`).

## 2. Explanations

- [ ] 2.1 Add the `explanations` section with one `explain` entity naming an aggregate or a calculation of the resource (Spark cannot add an option to Ash's own `aggregate` and `calculate` entities); for an aggregate, build the source query from its `relationship_path`, `join_filters` and `filter`, through its `read_action` when it names one, and refuse at compile time an aggregate with `related?: false`; for a calculation, require a module answering `source(record, context) :: Ash.Query.t()` and `fold(rows) :: term()`; add the function that returns the source `Ash.Query` scoped to one record without reading it; verify `platform/FR-218/S1`; oracle: building the query from the relationship path without the aggregate's `filter` returns S1's unposted movements.
- [ ] 2.2 Count the source rows the actor's policies hide: the same source query counted with `authorize?: false` inside the actor's tenant, minus the rows returned, both reads in one transaction where the data layer has one; return the count with no attribute of a hidden row; verify `platform/FR-111/S1`; oracle: counting with `authorize?: false` and no tenant counts another tenant's movements, and returning the unauthorized rows with fields nulled leaks their number and keys.

## 3. Derived test

- [ ] 3.1 Add the explain kit `Lagrange.Resource.Test.Explain` beside `Lagrange.Resource.Test.Transitions` in `lagrange_resource`'s `test_kit/` (`testing/FR-1012`): per `explain`, a `stream_data` property that writes generated source rows, reads the value and its explanation as an actor who may read every row, and asserts that the fold of the returned rows (a sum, count, min, max or list per aggregate kind, the declared `fold/1` for a calculation) equals the value, failing with the value's name and the difference; verify `testing/FR-1014/S1`; oracle: a kit that reads the value a second time instead of folding the returned rows passes S1's calculation whose source query returns unposted rows.

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate explain-a-computed-number --strict`.
