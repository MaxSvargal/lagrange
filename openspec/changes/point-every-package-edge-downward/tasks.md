## 1. Edge rule

- [ ] 1.1 Write `packages/gatehouse/test/gatehouse/graph/layer_edges_test.exs` first for `platform/FR-155/S1` and `S2`. Verify red: S1 passes the check on `main`. {tier: standard}
- [ ] 1.2 Add the `mix.exs` edge rule by D3 to the step that runs the layer check (the `layers` step, or `surface` if `declare-the-public-surface-in-one-place` D4 has folded it), and move the engine to `platform` by D4. Verify 1.1, and that the check lists exactly the three known wrong-way edges on this tree.

## 2. Installers

- [ ] 2.1 Write `packages/lagrange_payments/test/mix/tasks/install_composes_test.exs` for `platform/FR-155/S3` first, with a golden copy of today's written files. Verify it passes on `main` for the files and fails on the `mix.exs` edge. {tier: standard}
- [ ] 2.2 Move generation into `lagrange_gen` and compose by name by D2 in payments and AI, and drop both `lagrange_gen` edges. Verify 2.1 and the AI installers' tests.

## 3. Dev package

- [ ] 3.1 Write `packages/lagrange_devtools/test/release_without_tools_test.exs` for `platform/FR-154/S1` and `S2` first. Verify red. {tier: standard}
- [ ] 3.2 Create `lagrange_devtools`, move the upgrader (with `covers:`, `--dry-run` and the `rename_call/3` notices already in it) and the playbook task by D1, add the kernel's last step by D5, and drop the kernel's deploy and Igniter edges and the three `reaches` rows. Verify 3.1, `mix test` in kernel and devtools, and record kernel `lib` lines as `MEASURED`.

## 4. Products and gates

- [ ] 4.1 Upgrade Reelsberry, then Axonn, across the move. Verify `mix prepush` in each and that their prod releases build.
- [ ] 4.2 Run `mix precommit`, `mix openspec.check` and `openspec validate point-every-package-edge-downward --strict`.
