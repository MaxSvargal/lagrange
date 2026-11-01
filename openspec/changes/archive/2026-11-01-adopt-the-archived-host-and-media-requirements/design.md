## Context

The requirements below were written in the product against code that has since
moved here. Each was checked against this repository's code on 2026-11-01.

## Decisions

- **Ids keep their number where it is free.** Ids are permanent, and
  `gatehouse` and `lagrange_host` already cite `deployment/FR-075` and `FR-076`.
  Only `model-access/FR-054` collides, so the requirement takes an id from
  `mix gatehouse.openspec.id_next`.
- **Generic text.** `axonn-as` reads `lagrange-as`; `/etc/axonn/` reads
  `/etc/<product>/`; `ops/host` and `ops/deploy` read "a product's own host
  scripts"; `docker/sandbox-prewarm/mix.lock` reads "the lock of the prebuilt
  dependency set"; the dictation scenario reads as a kept transcription.
- **The sentence stays with the product.** `FR-056/S3` drops "each with a
  sentence it can act on": the provider answers an outcome, and the product's
  own journey graded the sentence. `FR-046` still holds the gateway to it.
- **`FR-016` cites no unheld id.** `deployment/FR-043` stays with the product,
  so the escrow exception names the escrow without the id. The evidence line
  linked an archive this repository does not hold and is dropped.

### Id mapping

| Product id | Lagrange id |
|---|---|
| `deployment/FR-075`, `FR-076`, `FR-077`, `FR-078`, `FR-086` | unchanged |
| `deployment/FR-016`, `model-access/FR-046` (modified) | unchanged |
| `model-access/FR-054` | `model-access/FR-056` |
| `model-access/FR-055` | unchanged |

### What the code holds

Host paths are under `packages/lagrange_host/priv/`.

| Requirement | State | Where |
|---|---|---|
| `deployment/FR-016` | implemented | `ansible/roles/escrow`, `ansible/roles/accounts/tasks/restore.yml` |
| `deployment/FR-075` | implemented; the literal-name rule matches only the old product's names | `ansible/roles/accounts/templates/accounts.env.j2`, `bin/accounts.sh`, `Gatehouse.SourceRules.Shell` |
| `deployment/FR-076` | implemented | `ansible/roles/toolchain/templates/lagrange-as.j2`, `Gatehouse.SourceRules.Shell` |
| `deployment/FR-077` | not implemented: `bin/deploy.sh --push` checks out and builds but converges nothing and `push_tags` has no reader; only the root `git` call holds (`safe.directory`) | `bin/deploy.sh` |
| `deployment/FR-078` | not implemented: no `push_deploy` scenario; `LagrangeHost.Molecule` can run a product's | `ansible/molecule/` |
| `deployment/FR-086` | implemented | `ansible/roles/platform/templates/slot.env.j2`, `ansible/roles/platform/defaults/main.yml` |
| `model-access/FR-046` | implemented | `Lagrange.ModelAccess.Media` |
| `model-access/FR-055` | implemented | `Lagrange.ModelAccess.Media`, private `done/6` and `meter/3` |
| `model-access/FR-056` | implemented | `LagrangeMedia.Providers.OpenAI`, `Lagrange.ModelAccess.Transcription.OpenAI` |

### Scenario links

| Scenarios | Test |
|---|---|
| `deployment/FR-075/S1` | `packages/lagrange_host/test/accounts_sh_test.exs` |
| `deployment/FR-075/S2`, `FR-076/S2` | `packages/gatehouse/test/gatehouse/source_rules/shell_test.exs` |
| `deployment/FR-076/S1` | `packages/lagrange_host/test/lagrange_as_test.exs` |
| `deployment/FR-086/S1`, `S2` | `packages/lagrange_engine/test/lagrange/engine/slot_nodes_test.exs` |
| `model-access/FR-056/S1`--`S3` | `packages/lagrange_model_access/test/lagrange_media/openai_test.exs` |
| `model-access/FR-046/S1`--`S3` | as before, `media_gateway_test.exs` |
| `deployment/FR-016/S3` | baseline; only the `escrow` Molecule scenario grades it, and no ExUnit test runs that |
| `deployment/FR-077/S1`, `S2`, `FR-078/S1` | baseline; the behaviour is absent here |
| `model-access/FR-055/S1`, `S2` | baseline; no test here calls `finish: false` and counts records |

## Reuse record

`Lagrange.ModelAccess.Media`, `LagrangeMedia.Providers.OpenAI`,
`Gatehouse.SourceRules.Shell`, `LagrangeHost.Molecule`, and the
`accounts`, `toolchain`, `escrow` and `platform` roles: all existing, none changed.

## Enforcement

`mix openspec.check`: scenario links, cited ids and the obligation lock.
