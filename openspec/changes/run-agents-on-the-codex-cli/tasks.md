## 1. Catalog and tier

- [x] 1.1 Write `model-access/FR-028/S3` and `S4` first in `packages/lagrange_model_access/test/lagrange/model_access/catalog_test.exs`; red with no OpenAI rows. Then add the `:openai` provider, the Codex models a ChatGPT plan serves (ids fixed by task 2.1's fixtures; until then the ids of design "Context"), each row's harness kind, `:openai` in `Tier.provider`'s constraint, and the same-kind fallback refusal, by design D1 and D4. Verify the two scenarios and `FR-028/S1`, `S2`. Fault-injection plan: accept a fallback on the same kind; S4 passes the binding and fails. Oracle: a catalog row without a kind fails S3's kind assertion.

## 2. The Codex kind

- [x] 2.1 {person: person/001-record-engine-turns-of-codex-exec.md} Record the engine's Codex fixtures on a current CLI signed in with ChatGPT. Verify each fixture parses and names its CLI version. {no-behavior: recorded fixtures from a real CLI; graded by 2.2 and 3.1}
- [x] 2.2 Write `model-access/FR-078/S1` to `S4` first in `packages/lagrange_model_access/test/lagrange/model_access/cli/codex_test.exs` over 2.1's fixtures; red with no `codex_cli` kind in `Cli`. Then add the kind's arguments, `CODEX_HOME` with the generated `config.toml`, and the translation of design D2, as the `codex_cli` reader under `Cli`, including usage-limit and rate-limit classification. Update D2's table from the fixtures. Verify the four scenarios and the existing `cli_launch_golden_test.exs` unchanged for Claude. Fault-injection plan: map `turn.completed` usage to zeros when absent; S3 fails. Oracle: an `Edit` tool_use missing for `file_change` fails S2's transcript count.
- [x] 2.3 Write `model-access/FR-081/S1` to `S3` first in `codex_test.exs` (S3 on the confinement probe already used by the Claude launch tests, tagged as they are); red while the Codex env inherits the Claude credential. Then build the Codex child's environment and grants by design D3, dropping `CLAUDE_CODE_OAUTH_TOKEN`, `ANTHROPIC_API_KEY` and `OPENAI_API_KEY`, and refuse an unconfined Codex launch. Verify the three scenarios. Fault-injection plan: leave `OPENAI_API_KEY` in the env; S1 fails. Oracle: reading the host `~/.codex/config.toml` fails S2.

## 3. Sign-in file

- [x] 3.1 Write `model-access/FR-079/S1` to `S4` first in `packages/lagrange_model_access/test/lagrange/model_access/cli/codex_auth_test.exs` with a fake child that rewrites its `auth.json`; red with no copy. Then add the copy, the compare-and-rename write-back under the `:global` lock, the refresh-age lock, `availability/0` for the kind, and the tokens in `Cli.Redact`, by design D5. Verify the four scenarios. Fault-injection plan: write back without the lock; S2's interleaving check fails. Oracle: writing back an older copy over a newer one fails S2's refresh-time assertion.

## 4. Fallback

- [x] 4.1 Write `model-access/FR-080/S1` to `S5` first in `packages/lagrange_model_access/test/lagrange/model_access/cli/fallback_test.exs` with a double driver per kind; red with no fallback. Then add `fallback:` to the tier binding in `Cli.Args` configuration, the crossing in `Cli.Invoke.invoke_metered/5`, the asked/served/reason fields on the invocation and the recorded interaction, the kind's hold, and the telemetry event, by design D4; `Lagrange.Engine.Roles.Model.Guard` accepts a host where either kind is available. Verify the five scenarios and the existing `invoke_metered` tests. Fault-injection plan: cross kinds after a tool call; S3 fails on a doubled launch. Oracle: a fallback that itself falls back fails S4's single-hold assertion.

## 5. Host and docs

- [x] 5.1 Install `codex` beside `claude` in the platform host role and add `CODEX_AUTH_FILE` (unset by default) to its env template; document signing a host in and the one-sign-in-per-host rule in the model access how-to. Verify `ansible-playbook --check` on the role and `mix openspec.check`. {no-behavior: host packaging and docs}
  - [x] 5.1.1 Stable part: `packages/lagrange_host/priv/ansible/roles/platform/defaults/main.yml`, `packages/lagrange_host/priv/ansible/roles/platform/tasks/release_env.yml`, `packages/lagrange_model_access/usage-rules/credentials.md`
- [x] 5.2 Update `.claude/skills/lagrange-framework/references/lagrange_model_access/engine_ports.md`: two kinds, the fallback key, `CODEX_AUTH_FILE`. Verify `mix openspec.check`. {no-behavior: docs}
