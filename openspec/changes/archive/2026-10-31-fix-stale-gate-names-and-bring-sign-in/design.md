## Decisions

Read 2026-10-31 at 64547256.

| Name in the spec | Found | Decision |
|---|---|---|
| `mix axonn.config.resolve`, `.export`, `.import` | Lagrange has `lagrange.config.*` | Rename |
| `mix axonn.experiment.replay`, `mix axonn.prompt.render` | Only in Axonn, over `Replays.Command` and `Prompt.Preview` | Name the module; the task as Axonn's |
| `mix mutants.check`, `mix design.lint` | Only in Axonn; Lagrange holds the recorder and no design gate | Name the role; the task as Axonn's |
| `mix lint.comments` (FR-407) | Only in Axonn, and its glob is a path Axonn no longer holds | Name `old_names`, which catches any `axonn` line under `packages/` |
| `axonn-framework` | Renamed | `lagrange-framework` |

`web-shell/FR-407` is checked more broadly than it reads: `old_names` matches
the word `axonn`, less the rows of `ops/baselines/old_names.tsv`. Adding
`Axonn.Design.Variant` to a shell moduledoc failed `source_rules`.

`verification/FR-026` is outside the requested lines and carries the same
stale name, so it moved with `FR-025`.

`testing/FR-087/S1`-`S3` are graded in Axonn's `dev_sign_in_test.exs`, so they
get baseline rows here. `S4` is graded by the kit's compile test.
