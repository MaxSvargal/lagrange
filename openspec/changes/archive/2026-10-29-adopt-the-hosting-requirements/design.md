## Context

The product archived the requirements below in its own specs before the
hosting code left for `lagrange_hosting`. Its promoted and twin tests here
already grade them; only the text and the scenario keys are missing.

## Decisions

- **Ids keep their prefix.** Ids are permanent and a prefix names a
  namespace, not a directory, so each requirement keeps its product id, as
  `agents/FR-489` did when it moved here. Code in `lagrange_hosting` already
  cites these ids; renumbering would orphan every citation. The product
  removes the same ids, so nothing is held twice.
- **Two capabilities, one per domain.** Declarative capabilities match a
  domain kebab-cased: `Lagrange.Hosting` is `hosting`,
  `Lagrange.Hosting.Routing` is `hosting-routing`.
- **Generic text.** Evidence lines, links to product requirements that stay
  in the product (`sandbox/FR-101`, `sandbox/FR-105`, `routing/FR-003`) and
  the `FR-111` anchor history are dropped. "Design-frame origin" reads "the
  platform's own frame origins".
- **Three scenarios stay graded by a product.** `sandbox/FR-111/S1` and
  `S2` need a product's materializer and a Docker publish; `S5` reads a
  product's runtime config. They take rows in
  `ops/baselines/unlinked_scenarios.baseline`, as `deployment/FR-091` did.

### Id mapping

| Product id | Lagrange id | Capability |
|---|---|---|
| `agents/FR-490` | `agents/FR-490` | `hosting` |
| `agents/FR-491` | `agents/FR-491` | `hosting` |
| `sandbox/FR-109` | `sandbox/FR-109` | `hosting` |
| `sandbox/FR-111` | `sandbox/FR-111` | `hosting` |
| `sandbox/FR-253` | `sandbox/FR-253` | `hosting` |
| `sandbox/FR-257` | `sandbox/FR-257` | `hosting` |
| `routing/FR-034` | `routing/FR-034` | `hosting-routing` |
| `routing/FR-040` | `routing/FR-040` | `hosting-routing` |
| `routing/FR-041` | `routing/FR-041` | `hosting-routing` |
| `routing/FR-042` | `routing/FR-042` | `hosting-routing` |
| `routing/FR-043` | `routing/FR-043` | `hosting-routing` |
| `routing/FR-047` | `routing/FR-047` | `hosting-routing` |
| `routing/FR-049` | `routing/FR-049` | `hosting-routing` |

### Scenario links

Paths are under `packages/lagrange_hosting/test/`.

| Scenarios | Test |
|---|---|
| `agents/FR-490/S1`, `S2` | `lagrange/hosting/mix_command_test.exs` |
| `agents/FR-491/S1`, `S2` | `lagrange/hosting/completion_build_wait_test.exs` |
| `sandbox/FR-109/S1`--`S3`, `S6`, `S7` | `promoted/docker_defaults_test.exs` (ported) |
| `sandbox/FR-109/S4`, `S5` | `promoted/image_autobuild_test.exs` |
| `sandbox/FR-111/S3`, `S4`, `S6` | `promoted/prewarm_a_beam_sandbox_from_the_host/prebuilt_decision_test.exs` |
| `sandbox/FR-111/S1`, `S2`, `S5` | baseline; a product grades them |
| `sandbox/FR-253/S1`, `S2` | `lagrange/hosting/publish/from_development_test.exs` |
| `sandbox/FR-257/S1` | `lagrange/hosting/deployment_phase_times_test.exs` (ported) |
| `sandbox/FR-257/S2` | `lagrange/hosting/publish/estimate_test.exs` |
| `routing/FR-034/S1`--`S3` | `lagrange/hosting/routing/platform_host_authorization_test.exs` |
| `routing/FR-040/S1` | `promoted/a_project_holds_one_label_test.exs` |
| `routing/FR-040/S2` | `promoted/renaming_a_project_does_not_move_its_address_test.exs` (ported) |
| `routing/FR-041/S1` | `promoted/allocation_always_yields_a_label_test.exs` |
| `routing/FR-041/S2` | `promoted/concurrent_allocation_yields_distinct_labels_test.exs` (ported) |
| `routing/FR-042/S1` | `promoted/the_label_to_hostname_map_is_injective_test.exs` |
| `routing/FR-043/S1` | `promoted/a_reserved_or_taken_label_is_walked_past_test.exs` |
| `routing/FR-047/S1` | `promoted/a_non_ascii_project_name_produces_a_readable_label_test.exs` |
| `routing/FR-049/S1`--`S3` | `promoted/route_set_test.exs` |

## Reuse record

- The existing `lagrange_hosting` twins; `Lagrange.Platform.DataCase` and
  its `:committing` tag for the concurrency port;
  `Lagrange.Hosting.FullstackImage` for the Docker defaults in place of the
  product's image name.

## Enforcement

`mix openspec.check`: `scenario_links` resolves every key above, and
`unlinked_scenarios` holds the three baseline rows.

## Risks / Trade-offs

- **The product holds the ids until its pin moves.** Until the product
  takes this commit, both repositories state the requirements. The product's
  removal change lands with that pin.
