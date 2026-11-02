# Axonn's environment variables, sorted

Axonn HEAD 0d11bf790. Lagrange worktree HEAD e44ff055a. Axonn's pin is e6e5661ff, 12 commits behind.

## Count

Measured by parsing `config/*.exs` to an AST and walking `System.get_env`, `System.fetch_env!`, `System.fetch_env`, `System.put_env` and `System.delete_env`. Three sites in `runtime.exs` read a name from a list (`:471`, `:488`, `:529`) and are expanded to one row per listed name. The two `<dynamic>` rows outside `runtime.exs` have no fixed name.

| Measure | Count |
|---|---|
| `runtime.exs` rows below, after expansion | 108 |
| `runtime.exs` distinct names, after expansion | 91 |
| `runtime.exs` calls in the AST, before expansion | 105 (`get_env` 103, `fetch_env!` 1, `delete_env` 1) |
| `runtime.exs` distinct literal names, before expansion | 88 |
| `runtime.exs` lines a `get_env` or `fetch_env` grep finds | 103 |
| Rows outside `runtime.exs` | 46 |
| `AXONN_*` rows outside `runtime.exs` | 34 |
| Proposal's figure for `runtime.exs` | 95 |

95 is not reproduced by any cut measured here. The method behind it is not stated. `runtime.exs:610` is `"AXONN_SANDBOX_TOOLCHAIN" |> System.get_env("")`, a form a name-after-the-paren grep misses, and `runtime.exs:420` holds two reads on one line.

## `config/runtime.exs`

`new name` is filled for a platform setting. `note` is an addition to the requested columns. A `delete_env` row is marked in it.

| file:line | variable | group | new name | note |
|---|---|---|---|---|
| config/runtime.exs:8 | `PORT` | ecosystem convention |  |  |
| config/runtime.exs:15 | `POLY_PIZZA_API_KEY` | ecosystem convention |  | judgment: D2 names no such provider key |
| config/runtime.exs:23 | `TELEGRAM_BOT_TOKEN` | ecosystem convention |  | judgment: D2 names no such provider key |
| config/runtime.exs:24 | `TELEGRAM_BOT_USERNAME` | platform setting | `LAGRANGE_TELEGRAM_BOT_USERNAME` | judgment: the token keeps the provider's name, this is the platform's own setting |
| config/runtime.exs:25 | `TELEGRAM_WEBHOOK_SECRET` | platform setting | `LAGRANGE_TELEGRAM_WEBHOOK_SECRET` | judgment, same split |
| config/runtime.exs:26 | `AXONN_OPERATOR_TELEGRAM_CHAT_ID` | platform setting | `LAGRANGE_OPERATOR_TELEGRAM_CHAT_ID` |  |
| config/runtime.exs:30 | `AXONN_CAPTURE_SLOTS` | product's own setting |  | feeds `:axonn` Oban queue |
| config/runtime.exs:41 | `DATABASE_URL` | ecosystem convention |  |  |
| config/runtime.exs:47 | `ECTO_IPV6` | ecosystem convention |  | the name Phoenix's generator writes |
| config/runtime.exs:52 | `AXONN_TENANT_STORAGE_ROOT` | platform setting | `LAGRANGE_TENANT_STORAGE_ROOT` |  |
| config/runtime.exs:61 | `AXONN_OBJECTS_ENDPOINT` | platform setting | `LAGRANGE_OBJECTS_ENDPOINT` |  |
| config/runtime.exs:62 | `AXONN_OBJECTS_BUCKET` | platform setting | `LAGRANGE_OBJECTS_BUCKET` |  |
| config/runtime.exs:63 | `AXONN_OBJECTS_REGION` | platform setting | `LAGRANGE_OBJECTS_REGION` |  |
| config/runtime.exs:64 | `AXONN_OBJECTS_ACCESS_KEY_ID` | platform setting | `LAGRANGE_OBJECTS_ACCESS_KEY_ID` |  |
| config/runtime.exs:65 | `AXONN_OBJECTS_SECRET_ACCESS_KEY` | platform setting | `LAGRANGE_OBJECTS_SECRET_ACCESS_KEY` |  |
| config/runtime.exs:66 | `AXONN_OBJECTS_BROWSER_ENDPOINT` | platform setting | `LAGRANGE_OBJECTS_BROWSER_ENDPOINT` |  |
| config/runtime.exs:71 | `SANDBOX_CREDENTIAL_KEY` | platform setting | `LAGRANGE_SANDBOX_CREDENTIAL_KEY` | feeds `:ash_sandbox`, `AshSandbox.EncryptedSecret` |
| config/runtime.exs:80 | `METERING_DEIDENTIFICATION_KEY` | platform setting | `LAGRANGE_METERING_DEIDENTIFICATION_KEY` |  |
| config/runtime.exs:89 | `EXA_API_KEY` | ecosystem convention |  | judgment: D2 names no such provider key |
| config/runtime.exs:97 | `UNSPLASH_ACCESS_KEY` | ecosystem convention |  | judgment: D2 names no such provider key |
| config/runtime.exs:98 | `PEXELS_API_KEY` | ecosystem convention |  | judgment: D2 names no such provider key |
| config/runtime.exs:116 | `GEMINI_API_KEY` | ecosystem convention |  | judgment: D2 names no such provider key |
| config/runtime.exs:120 | `AXONN_AI_OPENAI_KEY` | platform setting | `LAGRANGE_AI_OPENAI_KEY` | host side; same |
| config/runtime.exs:124 | `ANTHROPIC_API_KEY` | ecosystem convention |  |  |
| config/runtime.exs:131 | `POOL_SIZE` | ecosystem convention |  |  |
| config/runtime.exs:136 | `SECRET_KEY_BASE` | ecosystem convention |  |  |
| config/runtime.exs:144 | `PHX_HOST` | ecosystem convention |  |  |
| config/runtime.exs:156 | `PORT` | ecosystem convention |  |  |
| config/runtime.exs:161 | `AXONN_HTTP_BIND` | product's own setting |  | feeds Axonn's endpoints |
| config/runtime.exs:194 | `AXONN_BASE_DOMAIN` | platform setting | `LAGRANGE_BASE_DOMAIN` |  |
| config/runtime.exs:201 | `FRAME_PORT` | product's own setting |  | feeds an Axonn endpoint; no `<APP>_` prefix today |
| config/runtime.exs:206 | `INTERNAL_PORT` | platform setting | `LAGRANGE_INTERNAL_PORT` |  |
| config/runtime.exs:213 | `GALLERY_PORT` | product's own setting |  | feeds an Axonn endpoint; no `<APP>_` prefix today |
| config/runtime.exs:265 | `PLATFORM_ORIGINS` | platform setting | `LAGRANGE_PLATFORM_ORIGINS` |  |
| config/runtime.exs:285 | `DNS_CLUSTER_QUERY` | ecosystem convention |  | the name Phoenix's generator writes |
| config/runtime.exs:289 | `TOKEN_SIGNING_SECRET` | platform setting | `LAGRANGE_TOKEN_SIGNING_SECRET` |  |
| config/runtime.exs:295 | `IDENTITY_BASE_URL` | platform setting | `LAGRANGE_BASE_URL` | D2's row |
| config/runtime.exs:302 | `AXONN_ADMIN_HOST` | platform setting | `LAGRANGE_ADMIN_HOST` |  |
| config/runtime.exs:311 | `IDENTITY_BASE_URL` | platform setting | `LAGRANGE_BASE_URL` | D2's row |
| config/runtime.exs:323 | `ADMIN_PORT` | product's own setting |  | feeds an Axonn endpoint; no `<APP>_` prefix today |
| config/runtime.exs:333 | `IDENTITY_FROM` | platform setting | `LAGRANGE_IDENTITY_FROM` |  |
| config/runtime.exs:340 | `EXA_API_KEY` | ecosystem convention |  | judgment: D2 names no such provider key |
| config/runtime.exs:343 | `UNSPLASH_ACCESS_KEY` | ecosystem convention |  | judgment: D2 names no such provider key |
| config/runtime.exs:344 | `PEXELS_API_KEY` | ecosystem convention |  | judgment: D2 names no such provider key |
| config/runtime.exs:347 | `GEMINI_API_KEY` | ecosystem convention |  | judgment: D2 names no such provider key |
| config/runtime.exs:350 | `AXONN_AI_OPENAI_KEY` | platform setting | `LAGRANGE_AI_OPENAI_KEY` | host side; same |
| config/runtime.exs:353 | `ANTHROPIC_API_KEY` | ecosystem convention |  |  |
| config/runtime.exs:356 | `IDENTITY_BASE_URL` | platform setting | `LAGRANGE_BASE_URL` | D2's row |
| config/runtime.exs:363 | `AXONN_CONFIRMATION_LINK_ON_SCREEN` | platform setting | `LAGRANGE_CONFIRMATION_LINK_ON_SCREEN` |  |
| config/runtime.exs:370 | `AXONN_ADMIN_PASSWORD_AUTH` | platform setting | `LAGRANGE_ADMIN_PASSWORD_AUTH` |  |
| config/runtime.exs:380 | `AXONN_INTEGRATION_STRIPE` | product's own setting |  | test switch for Axonn's billing config; no row in the kit's tiers |
| config/runtime.exs:382 | `AXONN_SALES_CONTACT_URL` | product's own setting |  | D2's example, yet it feeds the framework key `:lagrange_billing :sales_contact_url` at `runtime.exs:383`, and no Axonn code reads it |
| config/runtime.exs:386 | `AXONN_BILLING_RATES` | platform setting | `LAGRANGE_BILLING_RATES` |  |
| config/runtime.exs:390 | `AXONN_BILLING_PROVIDER` | platform setting | `LAGRANGE_BILLING_PROVIDER` | D10's `billing do payments end` may absorb it |
| config/runtime.exs:393 | `STRIPE_SECRET_KEY` | ecosystem convention |  | judgment: D2 names no such provider key; fetch_env! |
| config/runtime.exs:402 | `AMERIABANK_CLIENT_ID` | ecosystem convention |  | judgment: D2 names no such provider key |
| config/runtime.exs:403 | `AMERIABANK_USERNAME` | ecosystem convention |  | judgment: D2 names no such provider key |
| config/runtime.exs:404 | `AMERIABANK_PASSWORD` | ecosystem convention |  | judgment: D2 names no such provider key |
| config/runtime.exs:405 | `AMERIABANK_MODE` | platform setting | `LAGRANGE_AMERIABANK_MODE` | judgment, same split |
| config/runtime.exs:406 | `AMERIABANK_BINDINGS` | platform setting | `LAGRANGE_AMERIABANK_BINDINGS` | judgment, same split |
| config/runtime.exs:407 | `AMERIABANK_LANGUAGE` | platform setting | `LAGRANGE_AMERIABANK_LANGUAGE` | judgment, same split |
| config/runtime.exs:408 | `AMERIABANK_CURRENCIES` | platform setting | `LAGRANGE_AMERIABANK_CURRENCIES` | judgment, same split |
| config/runtime.exs:416 | `AXONN_STRIPE_CONNECT_CLIENT_ID` | platform setting | `LAGRANGE_STRIPE_CONNECT_CLIENT_ID` |  |
| config/runtime.exs:420 | `AXONN_STRIPE_CONNECT_SECRET_KEY` | platform setting | `LAGRANGE_STRIPE_CONNECT_SECRET_KEY` |  |
| config/runtime.exs:420 | `STRIPE_SECRET_KEY` | ecosystem convention |  | judgment: D2 names no such provider key |
| config/runtime.exs:425 | `AXONN_RUN_HISTORY_COMPACTION_ENABLED` | platform setting | `LAGRANGE_RUN_HISTORY_COMPACTION_ENABLED` |  |
| config/runtime.exs:429 | `AXONN_SANDBOX_REAP_RECLAIM` | platform setting | `LAGRANGE_SANDBOX_REAP_RECLAIM` |  |
| config/runtime.exs:431 | `AXONN_SANDBOX_REAP_GRACE_SECONDS` | platform setting | `LAGRANGE_SANDBOX_REAP_GRACE_SECONDS` |  |
| config/runtime.exs:432 | `AXONN_SANDBOX_REAP_RETENTION_DAYS` | platform setting | `LAGRANGE_SANDBOX_REAP_RETENTION_DAYS` |  |
| config/runtime.exs:438 | `AXONN_IDLE_STOP_ENABLED` | platform setting | `LAGRANGE_IDLE_STOP_ENABLED` |  |
| config/runtime.exs:445 | `AXONN_SNAPSHOT_ROOT` | platform setting | `LAGRANGE_SNAPSHOT_ROOT` |  |
| config/runtime.exs:450 | `AXONN_SNAPSHOT_DEPTH` | platform setting | `LAGRANGE_SNAPSHOT_DEPTH` |  |
| config/runtime.exs:455 | `AXONN_PG_BIN_DIR` | platform setting | `LAGRANGE_PG_BIN_DIR` |  |
| config/runtime.exs:456 | `AXONN_SNAPSHOT_DB_HOST` | platform setting | `LAGRANGE_SNAPSHOT_DB_HOST` | dump host, a tenant-cluster address; `LAGRANGE_TENANT_DB_*` is the other candidate |
| config/runtime.exs:458 | `AXONN_SNAPSHOT_DB_PORT` | platform setting | `LAGRANGE_SNAPSHOT_DB_PORT` | same |
| config/runtime.exs:464 | `REFERO_API_TOKEN` | ecosystem convention |  | judgment: D2 names no such provider key |
| config/runtime.exs:471 | `UNISENDER_GO_API_KEY` | ecosystem convention |  | name listed at line 470; judgment: D2 names no such provider key |
| config/runtime.exs:471 | `UNISENDER_GO_ENDPOINT` | platform setting | `LAGRANGE_UNISENDER_GO_ENDPOINT` | name listed at line 470; judgment, same split |
| config/runtime.exs:488 | `AXONN_AI_ANTHROPIC_KEY` | platform setting | `LAGRANGE_AI_ANTHROPIC_KEY` | name listed at line 484; host side; the generated-app writes are other names, `AXONN_AI_GATEWAY` and `AXONN_AI_TOKEN` at `ai_token.ex:63,75` |
| config/runtime.exs:488 | `AXONN_AI_OPENAI_KEY` | platform setting | `LAGRANGE_AI_OPENAI_KEY` | name listed at line 485; host side; same |
| config/runtime.exs:488 | `AXONN_AI_GATEWAY_URL` | platform setting | `LAGRANGE_AI_GATEWAY_URL` | name listed at line 486; host side; same |
| config/runtime.exs:504 | `AXONN_CADDY_ADMIN_SOCKET` | platform setting | `LAGRANGE_CADDY_ADMIN_SOCKET` |  |
| config/runtime.exs:509 | `AXONN_PLATFORM_UPSTREAM` | platform setting | `LAGRANGE_PLATFORM_UPSTREAM` |  |
| config/runtime.exs:518 | `AXONN_SANDBOX_IMAGE_REBUILD` | platform setting | `LAGRANGE_SANDBOX_IMAGE_REBUILD` |  |
| config/runtime.exs:520 | `SANDBOX_CREDENTIAL_KEY_PREVIOUS` | platform setting | `LAGRANGE_SANDBOX_CREDENTIAL_KEY_PREVIOUS` | feeds the re-encryption task |
| config/runtime.exs:529 | `AXONN_DEMO_STRIPE_SECRET_KEY` | platform setting | `LAGRANGE_DEMO_STRIPE_SECRET_KEY` | name listed at line 528 |
| config/runtime.exs:535 | `AXONN_AI_GATEWAY_URL` | platform setting | `LAGRANGE_AI_GATEWAY_URL` | host side; same |
| config/runtime.exs:544 | `UNISENDER_GO_API_KEY` | ecosystem convention |  | judgment: D2 names no such provider key |
| config/runtime.exs:575 | `AXONN_SANDBOX_DB_PASSWORD` | platform setting | `LAGRANGE_SANDBOX_DB_PASSWORD` | D2's row; `old_names.tsv:193,194` freeze this name as `persisted: escrow`, and `old_names_upgrade_test.exs:92` asserts the upgrader keeps it. Tenant cluster's provisioner, as above |
| config/runtime.exs:592 | `AXONN_SANDBOX_DB_PASSWORD` | platform setting | `LAGRANGE_SANDBOX_DB_PASSWORD` | D2's row; `old_names.tsv:193,194` freeze this name as `persisted: escrow`, and `old_names_upgrade_test.exs:92` asserts the upgrader keeps it. Tenant cluster's provisioner, as above |
| config/runtime.exs:598 | `AXONN_DB_HOST` | platform setting | `LAGRANGE_TENANT_DB_HOST` |  |
| config/runtime.exs:610 | `AXONN_SANDBOX_TOOLCHAIN` | platform setting | `LAGRANGE_SANDBOX_TOOLCHAIN` |  |
| config/runtime.exs:614 | `AXONN_SANDBOX_PREWARM` | platform setting | `LAGRANGE_SANDBOX_PREWARM` |  |
| config/runtime.exs:625 | `AXONN_BROWSER_ROOT` | platform setting | `LAGRANGE_BROWSER_ROOT` |  |
| config/runtime.exs:678 | `AXONN_SANDBOX_DB_USERNAME` | platform setting | `LAGRANGE_SANDBOX_DB_USERNAME` | D2's row; the value is the tenant cluster's provisioner, so `LAGRANGE_TENANT_DB_USERNAME` is the other candidate |
| config/runtime.exs:696 | `AXONN_DB_PORT` | platform setting | `LAGRANGE_TENANT_DB_PORT` |  |
| config/runtime.exs:707 | `AXONN_SANDBOX_GATEWAY_SOCKET` | platform setting | `LAGRANGE_SANDBOX_GATEWAY_SOCKET` |  |
| config/runtime.exs:708 | `XDG_RUNTIME_DIR` | ecosystem convention |  | freedesktop |
| config/runtime.exs:709 | `XDG_RUNTIME_DIR` | ecosystem convention |  | freedesktop |
| config/runtime.exs:712 | `AXONN_SANDBOX_MECHANISMS` | platform setting | `LAGRANGE_SANDBOX_MECHANISMS` |  |
| config/runtime.exs:718 | `AXONN_SANDBOX_MECHANISMS` | platform setting | `LAGRANGE_SANDBOX_MECHANISMS` |  |
| config/runtime.exs:733 | `AXONN_SANDBOX_DEFAULT_ALLOWLIST` | product's own setting |  | feeds `:axonn :default_network_allowlist`, read at `apps/axonn/lib/axonn/studio/environments.ex:478`, no Lagrange reader; D2's `AXONN_SANDBOX_*` row does not hold for it |
| config/runtime.exs:744 | `AXONN_CADDY_RECONCILER` | platform setting | `LAGRANGE_CADDY_RECONCILER` |  |
| config/runtime.exs:752 | `AXONN_JOBS_START_PAUSED` | platform setting | `LAGRANGE_JOBS_START_PAUSED` |  |
| config/runtime.exs:757 | `AXONN_TRACING` | platform setting | `LAGRANGE_TRACING` |  |
| config/runtime.exs:760 | `OTEL_EXPORTER_OTLP_ENDPOINT` | ecosystem convention |  |  |
| config/runtime.exs:766 | `OTEL_TRACES_EXPORTER` | ecosystem convention |  |  |
| config/runtime.exs:768 | `OTEL_TRACES_EXPORTER` | ecosystem convention |  | delete_env |

| Group | Rows | Distinct names |
|---|---|---|
| ecosystem convention | 33 | 23 |
| platform setting | 67 | 60 |
| product's own setting | 8 | 8 |
| generated-app contract | 0 | 0 |

No generated-app contract variable is read in `runtime.exs`. The contract's writers and readers are `packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex:275-280`, `ai_token.ex:63,75`, `application_env.ex:85` and the fallback read at `materialized_app.ex:337`. `application_secret.ex:59` reserves the prefixes `LAGRANGE_` and `AXONN_`.

`MIX_ESBUILD_PATH` and `MIX_TAILWIND_PATH` at `runtime.exs:649` are written into the sandbox's `exec_env`, not read, and have no row.

## Other config files

All reads, not only `AXONN_*`.

| file:line | variable | group | new name | note |
|---|---|---|---|---|
| config/config.exs:3 | `LAGRANGE_PATH` | platform setting | `LAGRANGE_PATH` | already the name |
| config/config.exs:255 | dynamic key | not classifiable |  | the `.env` and `~/.config/pawl.env` loader; every name in those files, written with `put_env` |
| config/config.exs:255 | dynamic key | not classifiable |  | the `.env` and `~/.config/pawl.env` loader; every name in those files, written with `put_env`; put_env |
| config/config.exs:351 | `AXONN_BASE_DOMAIN` | platform setting | `LAGRANGE_BASE_DOMAIN` |  |
| config/config.exs:361 | `AXONN_SANDBOX_HOST_FROM_PROXY` | platform setting | `LAGRANGE_SANDBOX_HOST_FROM_PROXY` |  |
| config/config.exs:513 | `AXONN_REQUEST_SCRAPE_INTERVAL_SECONDS` | platform setting | `LAGRANGE_REQUEST_SCRAPE_INTERVAL_SECONDS` |  |
| config/config.exs:579 | `AXONN_TENANT_STORAGE_ROOT` | platform setting | `LAGRANGE_TENANT_STORAGE_ROOT` |  |
| config/config.exs:583 | `AXONN_OBJECTS_ENDPOINT` | platform setting | `LAGRANGE_OBJECTS_ENDPOINT` |  |
| config/config.exs:584 | `AXONN_OBJECTS_BUCKET` | platform setting | `LAGRANGE_OBJECTS_BUCKET` |  |
| config/config.exs:585 | `AXONN_OBJECTS_REGION` | platform setting | `LAGRANGE_OBJECTS_REGION` |  |
| config/config.exs:586 | `AXONN_OBJECTS_ACCESS_KEY_ID` | platform setting | `LAGRANGE_OBJECTS_ACCESS_KEY_ID` |  |
| config/config.exs:587 | `AXONN_OBJECTS_SECRET_ACCESS_KEY` | platform setting | `LAGRANGE_OBJECTS_SECRET_ACCESS_KEY` |  |
| config/config.exs:597 | `AXONN_DELEGATED_DRIVER` | platform setting | `LAGRANGE_DELEGATED_DRIVER` |  |
| config/dev.exs:3 | `LAGRANGE_PATH` | platform setting | `LAGRANGE_PATH` | already the name |
| config/dev.exs:16 | `AXONN_BASE_DOMAIN` | platform setting | `LAGRANGE_BASE_DOMAIN` |  |
| config/dev.exs:133 | `AXONN_SANDBOX_HOST_FROM_PROXY` | platform setting | `LAGRANGE_SANDBOX_HOST_FROM_PROXY` |  |
| config/dev.exs:209 | `AXONN_TENANT_STORAGE_ROOT` | platform setting | `LAGRANGE_TENANT_STORAGE_ROOT` |  |
| config/dev.exs:214 | `AXONN_OBJECTS_ENDPOINT` | platform setting | `LAGRANGE_OBJECTS_ENDPOINT` |  |
| config/dev.exs:215 | `AXONN_OBJECTS_BUCKET` | platform setting | `LAGRANGE_OBJECTS_BUCKET` |  |
| config/dev.exs:216 | `AXONN_OBJECTS_REGION` | platform setting | `LAGRANGE_OBJECTS_REGION` |  |
| config/dev.exs:217 | `AXONN_OBJECTS_ACCESS_KEY_ID` | platform setting | `LAGRANGE_OBJECTS_ACCESS_KEY_ID` |  |
| config/dev.exs:218 | `AXONN_OBJECTS_SECRET_ACCESS_KEY` | platform setting | `LAGRANGE_OBJECTS_SECRET_ACCESS_KEY` |  |
| config/dev.exs:242 | `AXONN_DEV_DESIGN_STREAM` | product's own setting |  | feeds Axonn's design stream adapter |
| config/dev.exs:252 | dynamic name | not classifiable |  | the names in `dev_credential_env`, `CLAUDE_CODE_OAUTH_TOKEN` in Axonn's value |
| config/test.exs:16 | `MIX_TEST_PARTITION` | ecosystem convention |  | Mix |
| config/test.exs:29 | `AXONN_WEB_TEST_PORT` | product's own setting |  |  |
| config/test.exs:36 | `AXONN_FRAME_TEST_PORT` | product's own setting |  |  |
| config/test.exs:43 | `AXONN_GALLERY_TEST_PORT` | product's own setting |  |  |
| config/test.exs:119 | `LAGRANGE_TEST_DB_PASSWORD` | platform setting | `LAGRANGE_TEST_DB_PASSWORD` | already the name |
| config/test.exs:122 | `LAGRANGE_TEST_DB_HOST` | platform setting | `LAGRANGE_TEST_DB_HOST` | already the name |
| config/test.exs:122 | `AXONN_DB_HOST` | platform setting | `LAGRANGE_DB_HOST` | the platform test repo's fallback, not the tenant cluster; `UPGRADING.md:54` names this target |
| config/test.exs:125 | `LAGRANGE_TEST_DB_PORT` | platform setting | `LAGRANGE_TEST_DB_PORT` | already the name |
| config/test.exs:125 | `AXONN_DB_PORT` | platform setting | `LAGRANGE_DB_PORT` | same |
| config/test.exs:127 | `LAGRANGE_TEST_DB_NAME` | platform setting | `LAGRANGE_TEST_DB_NAME` | already the name |
| config/test.exs:289 | `PW_TRACE` | ecosystem convention |  | judgment: Playwright debugging switch, test only |
| config/test.exs:290 | `PW_SCREENSHOT` | ecosystem convention |  | judgment: Playwright debugging switch, test only |
| config/test.exs:321 | `AXONN_INTEGRATION_CLI` | platform setting | `LAGRANGE_INTEGRATION_CLI` | the kit's switch is this name, `lagrange_test_kit/tiers.exs:30,31` |
| config/test.exs:370 | `AXONN_INTEGRATION_GIT` | product's own setting |  | test switch for Axonn's suite; no row in the kit's tiers |
| config/test.exs:375 | `AXONN_INTEGRATION_CLI` | platform setting | `LAGRANGE_INTEGRATION_CLI` | the kit's switch is this name, `lagrange_test_kit/tiers.exs:30,31` |
| config/test.exs:377 | `AXONN_INTEGRATION_CLI` | platform setting | `LAGRANGE_INTEGRATION_CLI` | the kit's switch is this name, `lagrange_test_kit/tiers.exs:30,31` |
| config/test.exs:497 | `AXONN_OBJECTS_ENDPOINT` | platform setting | `LAGRANGE_OBJECTS_ENDPOINT` |  |
| config/test.exs:498 | `AXONN_OBJECTS_BUCKET` | platform setting | `LAGRANGE_OBJECTS_BUCKET` |  |
| config/test.exs:499 | `AXONN_OBJECTS_REGION` | platform setting | `LAGRANGE_OBJECTS_REGION` |  |
| config/test.exs:500 | `AXONN_OBJECTS_ACCESS_KEY_ID` | platform setting | `LAGRANGE_OBJECTS_ACCESS_KEY_ID` |  |
| config/test.exs:501 | `AXONN_OBJECTS_SECRET_ACCESS_KEY` | platform setting | `LAGRANGE_OBJECTS_SECRET_ACCESS_KEY` |  |
| config/test.exs:566 | `AXONN_PROPERTY_RUNS` | product's own setting |  |  |

## `AXONN_DB_*`

Sources are `git -C axonn-elixir grep -n AXONN_DB_` over tracked files, and `git -C lagrange grep -n AXONN_DB_ -- packages ops`. Axonn's `openspec/` tree holds 91 more lines of planning prose. They are neither reads nor writes and have no row.

`mark` is the variable's meaning at that line. Where one value reaches a second role, `also` names it. `kind` is `read`, `write`, `assert`, `fixture` or `prose`, and `(test)` is a test file. Under D2 a `tenant` row's host-side read becomes `LAGRANGE_TENANT_DB_*`. A `generated-app` row stays. D2 gives no target for a `platform` row. `packages/lagrange_kernel/UPGRADING.md:53,54` gives `LAGRANGE_DB_*`.

### What D2 gets right and wrong

- Right on Axonn's production host. `config/runtime.exs:598,696` feed `:sandbox_database`, `ops/ansible/templates/axonn.env.j2:22,23` set them to the pgbouncer socket beside a separate platform `DATABASE_URL`, and `ops/host/graders.sh:17` says it outright.
- Too narrow everywhere else. In test, CI, dev and every compose suite, `AXONN_DB_HOST` and `AXONN_DB_PORT` name the platform's own test server. `config/test.exs:122,125` feed `Axonn.Repo` from them, and `ops/ci/env.sh:8,9` set them. The same value then reaches `runtime.exs:598,696` in the same VM, so one variable plays both roles on one server. A blanket rename to `LAGRANGE_TENANT_DB_*` would point `test.exs` at the wrong name. Splitting it means setting two variables in each of those places.
- `AXONN_DB_SUPERUSER` and `AXONN_DB_SUPERPASS` are neither of D2's two cases. They name a bootstrap superuser that works on either server, chosen by the caller of `superuser_config/2`. The repo's server for `Lagrange.Platform.Release`, and `:sandbox_database` for `apps/axonn/lib/axonn/release.ex:64-66` and `axonn.db.provisioner.ex`. They are unset on the production host (`ops/` sets them only in `ops/ci/env.sh`), so the release reports `skipped`. `UPGRADING.md:53` already maps them to `LAGRANGE_DB_SUPERUSER`.
- The names differ from one another. `AXONN_DB_NAME`, `AXONN_DB_USER` and `AXONN_DB_PASSWORD` are generated-app only, with no host-side read found. `AXONN_DB_HOST` and `AXONN_DB_PORT` are all three.
- The contract is not unchanged at the worktree. `credentials.ex:269-273` writes `LAGRANGE_DB_*` into a generated app beside the old names, and `lagrange_gen/lib/lagrange_gen/backend.ex:132-146` now emits apps that read `LAGRANGE_DB_*`. At Axonn's pin the writer has only the `AXONN_DB_*` names. The old names stay for deployed apps (`ops/baselines/old_names.tsv` reason, "deployed apps read these variables"). So `LAGRANGE_DB_*` means the tenant database inside a generated app and the platform's server on a host. D2's "never merges" holds per process, not per name.
- Today's freeze blocks the rename. `upgrade.ex:52` freezes all `AXONN_DB_` names, and `old_names_upgrade_test.exs:44,91` assert the upgrader leaves host-side `AXONN_DB_HOST`. Later work has to change both to move the host side.
- A stale comment. `credentials.ex:300` says an absolute `LAGRANGE_DB_HOST` is the pgbouncer socket. The pin's line 286 said `AXONN_DB_HOST`, which is what Axonn's `runtime.exs:598` reads. The rename rewrote a host-side statement to the platform's name.

### Totals

| mark | Axonn rows | Lagrange literal rows |
|---|---|---|
| platform | 73 | 23 |
| tenant | 13 | 6 |
| generated-app | 69 | 23 |
| all | 155 | 52 |

### Axonn

| file:line | kind | variables | mark | also | evidence |
|---|---|---|---|---|---|
| .env.example:7 | prose | `AXONN_DB_PORT` | platform |  | prose about `mix test` |
| .env.example:16 | prose | `AXONN_DB_HOST` | platform | tenant: `runtime.exs:598,696` read the same value | selects the server `mix test` uses; loaded by `config.exs:255` |
| .env.example:24 | write | `AXONN_DB_HOST` | platform | tenant: `runtime.exs:598,696` read the same value | selects the server `mix test` uses; loaded by `config.exs:255` |
| .env.example:28 | write | `AXONN_DB_PORT` | platform | tenant: `runtime.exs:598,696` read the same value | selects the server `mix test` uses; loaded by `config.exs:255` |
| .env.example:35 | write | `AXONN_DB_SUPERUSER` | platform | tenant: `postgres-init` also creates `axonn_provisioner` with it | `mix lagrange.db.roles`, `lagrange.db.own`, `compose.dev.yml` |
| .env.example:36 | write | `AXONN_DB_SUPERPASS` | platform | tenant: `postgres-init` also creates `axonn_provisioner` with it | `mix lagrange.db.roles`, `lagrange.db.own`, `compose.dev.yml` |
| .loop/conf.sh:124 | read | `AXONN_DB_HOST`, `AXONN_DB_PORT` | platform |  | the agent loop's test server probe |
| .loop/conf.sh:125 | read | `AXONN_DB_SUPERPASS`, `AXONN_DB_SUPERUSER` | platform |  | the agent loop's test server probe |
| .loop/conf.sh:294 | read | `AXONN_DB_HOST`, `AXONN_DB_PORT` | platform |  | the agent loop's test server probe |
| apps/axonn/dev/mix_tasks/openspec.ash.verify.ex:552 | prose | `AXONN_DB_HOST` | platform |  | chooses serial runs on a shared test server |
| apps/axonn/dev/mix_tasks/openspec.ash.verify.ex:556 | read | `AXONN_DB_HOST` | platform |  | chooses serial runs on a shared test server |
| apps/axonn/lib/axonn/release.ex:14 | prose | `AXONN_DB_SUPERPASS`, `AXONN_DB_SUPERUSER` | platform | tenant: `provisioner/0` uses the same superuser, `:64-66` | `roles` and `own` on the repo's server |
| apps/axonn/lib/axonn/release.ex:43 | prose | `AXONN_DB_SUPERUSER` | platform | tenant: `provisioner/0` uses the same superuser, `:64-66` | `roles` and `own` on the repo's server |
| apps/axonn/lib/axonn/release.ex:68 | prose | `AXONN_DB_SUPERUSER` | tenant |  | `superuser_config(provisioner, opts)` at `:66`, on `:sandbox_database` (`:64`) |
| apps/axonn/lib/mix/tasks/axonn.db.provisioner.ex:8 | prose | `AXONN_DB_SUPERUSER` | tenant |  | creates `axonn_provisioner` on the `:sandbox_database` server as this superuser |
| apps/axonn/test/axonn/accounts/local_identity_test.exs:183 | prose (test) | `AXONN_DB_HOST` | platform |  | a developer's or container's test server |
| apps/axonn/test/axonn/accounts/local_identity_test.exs:186 | prose (test) | `AXONN_DB_HOST` | platform |  | a developer's or container's test server |
| apps/axonn/test/axonn/design/backend/generation_ordering_test.exs:108 | assert (test) | `AXONN_DB_NAME` | generated-app |  | asserts the env file `credentials.ex:267` writes |
| apps/axonn/test/axonn/design/backend/generation_ordering_test.exs:109 | assert (test) | `AXONN_DB_USER` | generated-app |  | asserts the env file `credentials.ex:267` writes |
| apps/axonn/test/axonn/design/backend/generation_ordering_test.exs:132 | assert (test) | `AXONN_DB_USER` | generated-app |  | asserts the env file `credentials.ex:267` writes |
| apps/axonn/test/axonn/design/backend/storefront_journey_docker_test.exs:98 | assert (test) | `AXONN_DB_NAME` | generated-app |  | asserts the env file `credentials.ex:267` writes |
| apps/axonn/test/axonn/design/materializer/scaffold_runtime_test.exs:7 | prose (test) | `AXONN_DB_HOST` | generated-app |  | the scaffolded app's `runtime.exs` |
| apps/axonn/test/axonn/design/materializer/scaffold_runtime_test.exs:16 | prose (test) | `AXONN_DB_HOST` | generated-app |  | the scaffolded app's `runtime.exs` |
| apps/axonn/test/axonn/design/materializer/scaffold_runtime_test.exs:32 | prose (test) | `AXONN_DB_HOST`, `AXONN_DB_NAME`, `AXONN_DB_PASSWORD`, `AXONN_DB_PORT`, `AXONN_DB_USER` | generated-app |  | the scaffolded app's `runtime.exs` |
| apps/axonn/test/axonn/design/materializer/scaffold_runtime_test.exs:47 | prose (test) | `AXONN_DB_HOST` | generated-app |  | the scaffolded app's `runtime.exs` |
| apps/axonn/test/axonn/design/materializer/scaffold_runtime_test.exs:58 | prose (test) | `AXONN_DB_HOST` | generated-app |  | the scaffolded app's `runtime.exs` |
| apps/axonn/test/axonn/design/materializer/scaffold_runtime_test.exs:107 | write (test) | `AXONN_DB_HOST` | generated-app |  | the scaffolded app's `runtime.exs` |
| apps/axonn/test/axonn/design/materializer/scaffold_runtime_test.exs:108 | write (test) | `AXONN_DB_PORT` | generated-app |  | the scaffolded app's `runtime.exs` |
| apps/axonn/test/axonn/design/materializer/scaffold_runtime_test.exs:109 | write (test) | `AXONN_DB_NAME` | generated-app |  | the scaffolded app's `runtime.exs` |
| apps/axonn/test/axonn/design/materializer/scaffold_runtime_test.exs:110 | write (test) | `AXONN_DB_USER` | generated-app |  | the scaffolded app's `runtime.exs` |
| apps/axonn/test/axonn/design/materializer/scaffold_runtime_test.exs:111 | write (test) | `AXONN_DB_PASSWORD` | generated-app |  | the scaffolded app's `runtime.exs` |
| apps/axonn/test/axonn/design/materializer/scaffold_test.exs:97 | prose (test) | `AXONN_DB_HOST`, `AXONN_DB_NAME`, `AXONN_DB_PASSWORD`, `AXONN_DB_PORT`, `AXONN_DB_USER` | generated-app |  | the scaffolded app's `runtime.exs` |
| apps/axonn/test/axonn/hosting/application_secret_delivery_test.exs:163 | prose (test) | `AXONN_DB_PASSWORD` | generated-app |  | a tenant's own secret may not take the platform's reserved contract name |
| apps/axonn/test/axonn/hosting/application_secret_delivery_test.exs:169 | write (test) | `AXONN_DB_PASSWORD` | generated-app |  | a tenant's own secret may not take the platform's reserved contract name |
| apps/axonn/test/axonn/hosting/application_secret_delivery_test.exs:179 | prose (test) | `AXONN_DB_PASSWORD` | generated-app |  | a tenant's own secret may not take the platform's reserved contract name |
| apps/axonn/test/axonn/hosting/application_secret_delivery_test.exs:182 | assert (test) | `AXONN_DB_PASSWORD` | generated-app |  | a tenant's own secret may not take the platform's reserved contract name |
| apps/axonn/test/axonn/hosting/application_secret_test.exs:102 | prose (test) | `AXONN_DB_PASSWORD` | generated-app |  | a tenant's own secret may not take the platform's reserved contract name |
| apps/axonn/test/axonn/hosting/credentials_repair_test.exs:50 | prose (test) | `AXONN_DB_` | generated-app |  | sandbox `runtime.exs` source, matched by `credentials.ex:185` |
| apps/axonn/test/axonn/hosting/credentials_repair_test.exs:54 | read (test) | `AXONN_DB_HOST` | generated-app |  | sandbox `runtime.exs` source, matched by `credentials.ex:185` |
| apps/axonn/test/axonn/release/seed_skills_test.exs:29 | write (test) | `AXONN_DB_SUPERUSER` | platform |  | release run in a VM against the repo's server |
| apps/axonn/test/axonn/storage/repository_ignore_rules_test.exs:89 | write (test) | `AXONN_DB_PASSWORD` | generated-app |  | the `.axonn-db.env` file in a generated app's workspace |
| apps/axonn/test/mix/tasks/openspec_ash_verify_solo_test.exs:8 | write (test) | `AXONN_DB_HOST` | platform |  | the verifier's test server choice |
| apps/axonn/test/mix/tasks/openspec_ash_verify_solo_test.exs:9 | write (test) | `AXONN_DB_PORT` | platform |  | the verifier's test server choice |
| apps/axonn/test/mix/tasks/openspec_ash_verify_solo_test.exs:38 | assert (test) | `AXONN_DB_PORT` | platform |  | the verifier's test server choice |
| apps/axonn/test/mix/tasks/openspec_ash_verify_test.exs:1729 | assert (test) | `AXONN_DB_HOST` | platform |  | the verifier's test server choice |
| apps/axonn/test/mix/tasks/openspec_ash_verify_test.exs:1733 | prose (test) | `AXONN_DB_HOST` | platform |  | the verifier's test server choice |
| apps/axonn/test/mix/tasks/openspec_ash_verify_test.exs:1734 | assert (test) | `AXONN_DB_HOST` | platform |  | the verifier's test server choice |
| apps/axonn/test/mix_tasks/axonn.test.container.ex:19 | prose (test) | `AXONN_DB_HOST` | platform | tenant: the child VM's `runtime.exs:598,696` read the same value | the run database for `mix test` |
| apps/axonn/test/mix_tasks/axonn.test.container.ex:42 | read (test) | `AXONN_DB_HOST` | platform | tenant: the child VM's `runtime.exs:598,696` read the same value | the run database for `mix test` |
| apps/axonn/test/mix_tasks/axonn.test.container.ex:242 | write (test) | `AXONN_DB_HOST` | platform | tenant: the child VM's `runtime.exs:598,696` read the same value | the run database for `mix test` |
| apps/axonn/test/mix_tasks/axonn.test.container.ex:243 | write (test) | `AXONN_DB_PORT` | platform | tenant: the child VM's `runtime.exs:598,696` read the same value | the run database for `mix test` |
| apps/axonn/test/mix_tasks/axonn.test.container.ex:247 | write (test) | `AXONN_DB_SUPERUSER` | platform | tenant: the child VM's `runtime.exs:598,696` read the same value | the run database for `mix test` |
| apps/axonn/test/mix_tasks/axonn.test.container.ex:248 | write (test) | `AXONN_DB_SUPERPASS` | platform | tenant: the child VM's `runtime.exs:598,696` read the same value | the run database for `mix test` |
| apps/axonn/test/promoted/move_release_and_operator_tasks_to_the_platform/release_setup_test.exs:128 | write (test) | `AXONN_DB_SUPERUSER` | platform | tenant: the same run reaches `Axonn.Release.provisioner` | release run with or without the bootstrap superuser |
| apps/axonn/test/promoted/move_release_and_operator_tasks_to_the_platform/release_setup_test.exs:129 | write (test) | `AXONN_DB_SUPERPASS` | platform | tenant: the same run reaches `Axonn.Release.provisioner` | release run with or without the bootstrap superuser |
| apps/axonn/test/promoted/no_seeded_credentials_test.exs:65 | write (test) | `AXONN_DB_SUPERPASS`, `AXONN_DB_SUPERUSER` | platform | tenant: the same run reaches `Axonn.Release.provisioner` | release run with or without the bootstrap superuser |
| apps/axonn/test/promoted/platform_hardening_test.exs:34 | write (test) | `AXONN_DB_SUPERPASS`, `AXONN_DB_SUPERUSER` | platform | tenant: the same run reaches `Axonn.Release.provisioner` | release run with or without the bootstrap superuser |
| apps/axonn/test/promoted/platform_hardening_test.exs:117 | write (test) | `AXONN_DB_SUPERPASS`, `AXONN_DB_SUPERUSER` | platform | tenant: the same run reaches `Axonn.Release.provisioner` | release run with or without the bootstrap superuser |
| apps/axonn/test/promoted/release_entrypoints_test.exs:38 | write (test) | `AXONN_DB_SUPERUSER` | platform | tenant: the same run reaches `Axonn.Release.provisioner` | release run with or without the bootstrap superuser |
| apps/axonn/test/promoted/release_entrypoints_test.exs:56 | write (test) | `AXONN_DB_SUPERUSER` | platform | tenant: the same run reaches `Axonn.Release.provisioner` | release run with or without the bootstrap superuser |
| apps/axonn/test/promoted/release_entrypoints_test.exs:94 | write (test) | `AXONN_DB_SUPERUSER` | platform | tenant: the same run reaches `Axonn.Release.provisioner` | release run with or without the bootstrap superuser |
| apps/axonn/test/promoted/release_entrypoints_test.exs:95 | write (test) | `AXONN_DB_SUPERPASS` | platform | tenant: the same run reaches `Axonn.Release.provisioner` | release run with or without the bootstrap superuser |
| apps/axonn/test/promoted/retire_blueprints/fixtures/store_v1.json:12 | fixture | `AXONN_DB_*` | generated-app |  | a generated app's `runtime.exs` and `test_helper.exs`, as a fixture |
| apps/axonn/test/promoted/retire_blueprints/fixtures/store_v1.json:51 | fixture | `AXONN_DB_HOST`, `AXONN_DB_NAME`, `AXONN_DB_PASSWORD`, `AXONN_DB_PORT`, `AXONN_DB_USER` | generated-app |  | a generated app's `runtime.exs` and `test_helper.exs`, as a fixture |
| apps/axonn/test/promoted/role_separation_test.exs:14 | prose (test) | `AXONN_DB_HOST` | platform |  | "a shared server", the test server |
| apps/axonn/test/promoted/role_separation_test.exs:78 | prose (test) | `AXONN_DB_HOST` | platform |  | "a shared server", the test server |
| apps/axonn/test/promoted/sell_subscriptions_from_an_app/support/subscriptions_app.ex:480 | write (test) | `AXONN_DB_HOST` | generated-app |  | the five contract variables written for a generated app under test |
| apps/axonn/test/promoted/sell_subscriptions_from_an_app/support/subscriptions_app.ex:481 | write (test) | `AXONN_DB_PORT` | generated-app |  | the five contract variables written for a generated app under test |
| apps/axonn/test/promoted/sell_subscriptions_from_an_app/support/subscriptions_app.ex:482 | write (test) | `AXONN_DB_NAME` | generated-app |  | the five contract variables written for a generated app under test |
| apps/axonn/test/promoted/sell_subscriptions_from_an_app/support/subscriptions_app.ex:483 | write (test) | `AXONN_DB_USER` | generated-app |  | the five contract variables written for a generated app under test |
| apps/axonn/test/promoted/sell_subscriptions_from_an_app/support/subscriptions_app.ex:484 | write (test) | `AXONN_DB_PASSWORD` | generated-app |  | the five contract variables written for a generated app under test |
| apps/axonn/test/promoted/share_one_tuned_test_database/run_databases_test.exs:40 | prose (test) | `AXONN_DB_HOST` | platform |  | the run database's environment |
| apps/axonn/test/promoted/share_one_tuned_test_database/run_databases_test.exs:41 | prose (test) | `AXONN_DB_PORT` | platform |  | the run database's environment |
| apps/axonn/test/promoted/split_the_kit_into_generator_and_runtime/fixtures/vendored_app.json:6 | fixture | `AXONN_DB_HOST`, `AXONN_DB_NAME`, `AXONN_DB_PASSWORD`, `AXONN_DB_PORT`, `AXONN_DB_USER` | generated-app |  | a generated app's `runtime.exs` and `test_helper.exs`, as a fixture |
| apps/axonn/test/promoted/split_the_kit_into_generator_and_runtime/fixtures/vendored_app.json:30 | fixture | `AXONN_DB_*` | generated-app |  | a generated app's `runtime.exs` and `test_helper.exs`, as a fixture |
| apps/axonn/test/promoted/stand_up_the_admin_app/release_test.exs:115 | write (test) | `AXONN_DB_SUPERPASS`, `AXONN_DB_SUPERUSER` | platform | tenant: the same run reaches `Axonn.Release.provisioner` | release run with or without the bootstrap superuser |
| apps/axonn/test/promoted/stand_up_the_production_host/stand_up_the_production_host_test.exs:2865 | prose (test) | `AXONN_DB_PASSWORD` | generated-app |  | the comment says `PLATFORM_DB_PASSWORD`, not this; the latter is the generated app's |
| apps/axonn/test/support/generated_app_glue.ex:27 | write (test) | `AXONN_DB_HOST` | generated-app |  | the five contract variables written for a generated app under test |
| apps/axonn/test/support/generated_app_glue.ex:28 | write (test) | `AXONN_DB_PORT` | generated-app |  | the five contract variables written for a generated app under test |
| apps/axonn/test/support/generated_app_glue.ex:29 | write (test) | `AXONN_DB_NAME` | generated-app |  | the five contract variables written for a generated app under test |
| apps/axonn/test/support/generated_app_glue.ex:30 | write (test) | `AXONN_DB_USER` | generated-app |  | the five contract variables written for a generated app under test |
| apps/axonn/test/support/generated_app_glue.ex:31 | write (test) | `AXONN_DB_PASSWORD` | generated-app |  | the five contract variables written for a generated app under test |
| apps/axonn/test/support/release_vm.ex:53 | read (test) | `AXONN_DB_SUPERUSER` | platform |  | superuser on `repo_config()`'s server (`:50`) |
| apps/axonn/test/support/release_vm.ex:54 | read (test) | `AXONN_DB_SUPERPASS` | platform |  | superuser on `repo_config()`'s server (`:50`) |
| apps/axonn/test/support/release_vm.ex:80 | prose (test) | `AXONN_DB_HOST` | platform |  | superuser on `repo_config()`'s server (`:50`) |
| apps/axonn/test/support/release_vm.ex:94 | prose (test) | `AXONN_DB_HOST` | platform |  | superuser on `repo_config()`'s server (`:50`) |
| apps/axonn/test/test_helper.exs:36 | read (test) | `AXONN_DB_SUPERUSER` | platform |  | builds `DATABASE_URL` from `Axonn.Repo`'s host |
| apps/axonn/test/test_helper.exs:37 | read (test) | `AXONN_DB_SUPERPASS` | platform |  | builds `DATABASE_URL` from `Axonn.Repo`'s host |
| apps/axonn_admin/test/promoted/retire_blueprints/fixtures/store_v1.json:12 | fixture | `AXONN_DB_*` | generated-app |  | a generated app's `runtime.exs` and `test_helper.exs`, as a fixture |
| apps/axonn_admin/test/promoted/retire_blueprints/fixtures/store_v1.json:51 | fixture | `AXONN_DB_HOST`, `AXONN_DB_NAME`, `AXONN_DB_PASSWORD`, `AXONN_DB_PORT`, `AXONN_DB_USER` | generated-app |  | a generated app's `runtime.exs` and `test_helper.exs`, as a fixture |
| apps/axonn_web/test/axonn_web/live/application_secret_section_test.exs:80 | write (test) | `AXONN_DB_PASSWORD` | generated-app |  | a tenant's own secret may not take the platform's reserved contract name |
| apps/axonn_web/test/axonn_web/live/application_secret_section_test.exs:91 | prose (test) | `AXONN_DB_PASSWORD` | generated-app |  | a tenant's own secret may not take the platform's reserved contract name |
| config/runtime.exs:598 | read | `AXONN_DB_HOST` | tenant | platform server in dev and test, where one server plays both | feeds `config :lagrange_hosting, :sandbox_database` (line 692), unconditional across environments; readers `credentials.ex:296`, `data_store.ex:414`, `data_store/dump.ex:235` |
| config/runtime.exs:696 | read | `AXONN_DB_PORT` | tenant | platform server in dev and test, where one server plays both | feeds `config :lagrange_hosting, :sandbox_database` (line 692), unconditional across environments; readers `credentials.ex:296`, `data_store.ex:414`, `data_store/dump.ex:235` |
| config/test.exs:118 | prose | `AXONN_DB_PASSWORD` | generated-app |  | the comment says so; `:119` reads `LAGRANGE_TEST_DB_PASSWORD` instead |
| config/test.exs:120 | prose | `AXONN_DB_*` | tenant |  | the comment D2 cites; it names the production host only |
| config/test.exs:122 | read | `AXONN_DB_HOST` | platform | tenant: the same value reaches `runtime.exs:598,696` in the same VM | the fallback for `config :axonn, Axonn.Repo` in test, the platform's test repo |
| config/test.exs:125 | read | `AXONN_DB_PORT` | platform | tenant: the same value reaches `runtime.exs:598,696` in the same VM | the fallback for `config :axonn, Axonn.Repo` in test, the platform's test repo |
| config/test.exs:130 | prose | `AXONN_DB_HOST` | platform |  | partitions sharing the test repo's server |
| docker/Dockerfile.routing:57 | prose | `AXONN_DB_HOST` | platform | tenant: `runtime.exs:598,696` read the same value | takes `mix test` onto the compose server |
| docker/Dockerfile.routing:61 | write | `AXONN_DB_HOST` | platform | tenant: `runtime.exs:598,696` read the same value | takes `mix test` onto the compose server |
| docker/Dockerfile.routing:62 | write | `AXONN_DB_PORT` | platform | tenant: `runtime.exs:598,696` read the same value | takes `mix test` onto the compose server |
| docker/axonn-db-bridge.service:19 | prose | `AXONN_DB_HOST` | tenant |  | the comment says `:sandbox_database` already reads this variable and the dev repo does not (`dev.exs:23` is a literal) |
| docker/compose.loop.yml:42 | write | `AXONN_DB_HOST` | platform | tenant: `runtime.exs:598,696` read the same value | the compose suite's test server |
| docker/compose.loop.yml:43 | write | `AXONN_DB_PORT` | platform | tenant: `runtime.exs:598,696` read the same value | the compose suite's test server |
| docker/compose.platform.yml:36 | read | `AXONN_DB_SUPERUSER` | platform |  | the compose Postgres's superuser |
| docker/compose.platform.yml:37 | read | `AXONN_DB_SUPERPASS` | platform |  | the compose Postgres's superuser |
| docker/compose.platform.yml:83 | read | `AXONN_DB_SUPERUSER` | platform |  | the compose Postgres's superuser |
| docker/compose.platform.yml:84 | read | `AXONN_DB_SUPERPASS` | platform |  | the compose Postgres's superuser |
| docker/compose.routing.yml:92 | prose | `AXONN_DB_SUPERPASS`, `AXONN_DB_SUPERUSER` | platform | tenant: `runtime.exs:598,696` read the same value | the compose suite's test server |
| docker/compose.routing.yml:134 | write | `AXONN_DB_HOST` | platform | tenant: `runtime.exs:598,696` read the same value | the compose suite's test server |
| docker/compose.routing.yml:135 | write | `AXONN_DB_PORT` | platform | tenant: `runtime.exs:598,696` read the same value | the compose suite's test server |
| docker/isolation.sh:21 | write | `AXONN_DB_HOST`, `AXONN_DB_PORT` | platform | tenant: `runtime.exs:598,696` read the same value | the isolation suite's test server |
| docs/agents/testing-runs.md:46 | prose | `AXONN_DB_HOST` | platform |  | documents the `mix test` opt-out |
| docs/how-to/run-the-studio.md:227 | prose | `AXONN_DB_HOST` | platform |  | documents the `mix test` opt-out |
| docs/reference/commands.md:66 | prose | `AXONN_DB_HOST` | platform |  | documents the `mix test` opt-out |
| ops/ansible/templates/axonn.env.j2:22 | write | `AXONN_DB_HOST` | tenant |  | `lagrange_pgb_socket_dir` beside `DATABASE_URL=ecto://{{ lagrange_platform_db_user }}...` and `AXONN_SANDBOX_DB_*` (`tenant_provisioner`) |
| ops/ansible/templates/axonn.env.j2:23 | write | `AXONN_DB_PORT` | tenant |  | `lagrange_pgb_socket_dir` beside `DATABASE_URL=ecto://{{ lagrange_platform_db_user }}...` and `AXONN_SANDBOX_DB_*` (`tenant_provisioner`) |
| ops/ci/env.sh:8 | write | `AXONN_DB_HOST` | platform | tenant: `runtime.exs:598,696` read the same value in CI | "the CI-only cluster", `MIX_ENV=test` |
| ops/ci/env.sh:9 | write | `AXONN_DB_PORT` | platform | tenant: `runtime.exs:598,696` read the same value in CI | "the CI-only cluster", `MIX_ENV=test` |
| ops/ci/env.sh:10 | write | `AXONN_DB_SUPERUSER` | platform | tenant: `runtime.exs:598,696` read the same value in CI | "the CI-only cluster", `MIX_ENV=test` |
| ops/ci/env.sh:13 | read | `AXONN_DB_SUPERPASS` | platform | tenant: `runtime.exs:598,696` read the same value in CI | "the CI-only cluster", `MIX_ENV=test` |
| ops/ci/env.sh:14 | write | `AXONN_DB_SUPERPASS` | platform | tenant: `runtime.exs:598,696` read the same value in CI | "the CI-only cluster", `MIX_ENV=test` |
| ops/ci/env.sh:15 | write | `AXONN_DB_SUPERPASS` | platform | tenant: `runtime.exs:598,696` read the same value in CI | "the CI-only cluster", `MIX_ENV=test` |
| ops/host/MEASURED.md:321 | prose | `AXONN_DB_HOST` | tenant |  | the pgbouncer socket directory of the sandbox database |
| ops/host/axonn.env.example:83 | prose | `AXONN_DB_HOST` | tenant |  | section "The sandbox database, through pgbouncer" |
| ops/host/axonn.env.example:87 | write | `AXONN_DB_HOST` | tenant |  | section "The sandbox database, through pgbouncer" |
| ops/host/axonn.env.example:88 | write | `AXONN_DB_PORT` | tenant |  | section "The sandbox database, through pgbouncer" |
| ops/host/graders.sh:17 | prose | `AXONN_DB_*` | tenant |  | the comment says `AXONN_DB_*` stay as `axonn.env` has them, the tenant cluster's pgbouncer |
| spikes/native-clients/README.md:60 | prose | `AXONN_DB_*` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/README.md:71 | prose | `AXONN_DB_NAME` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/README.md:116 | prose | `AXONN_DB_*` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/desktop/config/runtime.exs:8 | read | `AXONN_DB_HOST` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/desktop/config/runtime.exs:19 | read | `AXONN_DB_PORT` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/desktop/config/runtime.exs:20 | read | `AXONN_DB_NAME` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/desktop/config/runtime.exs:21 | read | `AXONN_DB_USER` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/desktop/config/runtime.exs:22 | read | `AXONN_DB_PASSWORD` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/server/bin/db:26 | write | `AXONN_DB_HOST` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/server/bin/db:27 | write | `AXONN_DB_PORT` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/server/bin/db:28 | write | `AXONN_DB_USER` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/server/bin/db:29 | write | `AXONN_DB_PASSWORD` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/server/bin/db:30 | write | `AXONN_DB_NAME` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/server/config/runtime.exs:16 | read | `AXONN_DB_HOST` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/server/config/runtime.exs:27 | read | `AXONN_DB_PORT` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/server/config/runtime.exs:28 | read | `AXONN_DB_NAME` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/server/config/runtime.exs:29 | read | `AXONN_DB_USER` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/server/config/runtime.exs:30 | read | `AXONN_DB_PASSWORD` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/server/test/test_helper.exs:2 | prose (test) | `AXONN_DB_*` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/server/vendor/axonn_kit/lib/axonn_kit/backend.ex:44 | prose | `AXONN_DB_*` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/server/vendor/axonn_kit/lib/axonn_kit/backend.ex:104 | read | `AXONN_DB_HOST` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/server/vendor/axonn_kit/lib/axonn_kit/backend.ex:114 | read | `AXONN_DB_PORT` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/server/vendor/axonn_kit/lib/axonn_kit/backend.ex:115 | read | `AXONN_DB_NAME` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/server/vendor/axonn_kit/lib/axonn_kit/backend.ex:116 | read | `AXONN_DB_USER` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/server/vendor/axonn_kit/lib/axonn_kit/backend.ex:117 | read | `AXONN_DB_PASSWORD` | generated-app |  | spike app with a vendored copy of the contract; not shipped |
| spikes/native-clients/server/vendor/axonn_kit/lib/mix/tasks/axonn_kit.gen.backend.ex:6 | prose | `AXONN_DB_*` | generated-app |  | spike app with a vendored copy of the contract; not shipped |

### Lagrange worktree, literal

| file:line | kind | variables | mark | also | evidence |
|---|---|---|---|---|---|
| ops/lib/starter.ex:24 | write | `AXONN_DB_HOST` | platform |  | unset before the starter's checks; `UPGRADING.md:54` "in tests and the starter" |
| ops/lib/starter.ex:25 | write | `AXONN_DB_PORT` | platform |  | unset before the starter's checks; `UPGRADING.md:54` "in tests and the starter" |
| ops/test/gates/old_names_test.exs:23 | write (test) | `AXONN_DB_HOST` | generated-app |  | gate fixture, no real read; `:67` gives the reason "the generated-app contract" |
| ops/test/gates/old_names_test.exs:24 | write (test) | `AXONN_DB_HOST` | generated-app |  | gate fixture, no real read; `:67` gives the reason "the generated-app contract" |
| ops/test/gates/old_names_test.exs:62 | write (test) | `AXONN_DB_HOST` | generated-app |  | gate fixture, no real read; `:67` gives the reason "the generated-app contract" |
| ops/test/gates/old_names_test.exs:67 | prose (test) | `AXONN_DB_` | generated-app |  | gate fixture, no real read; `:67` gives the reason "the generated-app contract" |
| ops/test/gates/old_names_test.exs:88 | write (test) | `AXONN_DB_HOST` | generated-app |  | gate fixture, no real read; `:67` gives the reason "the generated-app contract" |
| ops/test/gates/old_names_test.exs:93 | prose (test) | `AXONN_DB_` | generated-app |  | gate fixture, no real read; `:67` gives the reason "the generated-app contract" |
| ops/test/gates/old_names_test.exs:107 | prose (test) | `AXONN_DB_` | generated-app |  | gate fixture, no real read; `:67` gives the reason "the generated-app contract" |
| packages/lagrange_gen/test/promoted/scaffold_generated_app_tests_on_the_kit/fixtures/old_app.json:8 | fixture | `AXONN_DB_*` | generated-app |  | a generated app's `runtime.exs`, as a fixture |
| packages/lagrange_gen/test/promoted/scaffold_generated_app_tests_on_the_kit/fixtures/old_app.json:31 | fixture | `AXONN_DB_HOST`, `AXONN_DB_NAME`, `AXONN_DB_PASSWORD`, `AXONN_DB_PORT`, `AXONN_DB_USER` | generated-app |  | a generated app's `runtime.exs`, as a fixture |
| packages/lagrange_host/CHANGELOG.md:17 | prose | `AXONN_DB_PASSWORD`, `AXONN_DB_USER` | platform |  | `migrator.env`'s old lines for the platform's migrator, which "nothing read" |
| packages/lagrange_host/CHANGELOG.md:85 | prose | `AXONN_DB_*` | generated-app | tenant | the sentence does not separate host from app; `old_names_upgrade_test.exs:17,44` shows host-side `AXONN_DB_HOST` is also left |
| packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex:185 | read | `AXONN_DB_` | generated-app |  | matches a sandbox's `runtime.exs` source to decide on a credential |
| packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex:275 | write | `AXONN_DB_HOST` | generated-app |  | the writer, beside `LAGRANGE_DB_*` at `:269-273`; values come from `:sandbox_database` |
| packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex:276 | write | `AXONN_DB_PORT` | generated-app |  | the writer, beside `LAGRANGE_DB_*` at `:269-273`; values come from `:sandbox_database` |
| packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex:277 | write | `AXONN_DB_NAME` | generated-app |  | the writer, beside `LAGRANGE_DB_*` at `:269-273`; values come from `:sandbox_database` |
| packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex:278 | write | `AXONN_DB_USER` | generated-app |  | the writer, beside `LAGRANGE_DB_*` at `:269-273`; values come from `:sandbox_database` |
| packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex:279 | write | `AXONN_DB_PASSWORD` | generated-app |  | the writer, beside `LAGRANGE_DB_*` at `:269-273`; values come from `:sandbox_database` |
| packages/lagrange_hosting/test/lagrange/hosting/credentials_test.exs:61 | prose (test) | `AXONN_DB_NAME` | generated-app |  | asserts the writer and an old app's read |
| packages/lagrange_hosting/test/lagrange/hosting/credentials_test.exs:62 | prose (test) | `AXONN_DB_PASSWORD` | generated-app |  | asserts the writer and an old app's read |
| packages/lagrange_hosting/test/lagrange/hosting/credentials_test.exs:73 | read (test) | `AXONN_DB_HOST` | generated-app |  | asserts the writer and an old app's read |
| packages/lagrange_hosting/test/lagrange/hosting/credentials_test.exs:85 | write (test) | `AXONN_DB_NAME` | generated-app |  | asserts the writer and an old app's read |
| packages/lagrange_hosting/test/lagrange/hosting/credentials_test.exs:87 | read (test) | `AXONN_DB_NAME` | generated-app |  | asserts the writer and an old app's read |
| packages/lagrange_kernel/CHANGELOG.md:11 | prose | `AXONN_DB_AUTOSTART` | platform |  | the `AXONN_DB_AUTOSTART` window of `lagrange.db.preflight` |
| packages/lagrange_kernel/CHANGELOG.md:88 | prose | `AXONN_DB_*` | generated-app | tenant | the upgrader leaves these; same ambiguity as the host changelog |
| packages/lagrange_kernel/UPGRADING.md:53 | prose | `AXONN_DB_AUTOSTART`, `AXONN_DB_SUPERPASS`, `AXONN_DB_SUPERUSER` | platform |  | the rename table maps these to `LAGRANGE_DB_*` |
| packages/lagrange_kernel/UPGRADING.md:54 | prose | `AXONN_DB_HOST`, `AXONN_DB_PORT` | platform |  | the rename table maps these to `LAGRANGE_DB_*` |
| packages/lagrange_kernel/UPGRADING.md:68 | prose | `AXONN_DB_*` | generated-app |  | "both written" |
| packages/lagrange_kernel/lib/mix/tasks/lagrange.db.preflight.ex:38 | prose | `AXONN_DB_AUTOSTART` | platform |  | autostarts the local Postgres |
| packages/lagrange_kernel/lib/mix/tasks/lagrange.db.preflight.ex:199 | read | `AXONN_DB_AUTOSTART` | platform |  | autostarts the local Postgres |
| packages/lagrange_kernel/lib/mix/tasks/lagrange.db.preflight.ex:203 | prose | `AXONN_DB_AUTOSTART` | platform |  | autostarts the local Postgres |
| packages/lagrange_kernel/test/mix/tasks/lagrange_db_preflight_test.exs:19 | write (test) | `AXONN_DB_AUTOSTART` | platform |  | autostart window |
| packages/lagrange_kernel/test/mix/tasks/lagrange_db_preflight_test.exs:35 | write (test) | `AXONN_DB_AUTOSTART` | platform |  | autostart window |
| packages/lagrange_kernel/test/mix/tasks/lagrange_db_preflight_test.exs:45 | write (test) | `AXONN_DB_AUTOSTART` | platform |  | autostart window |
| packages/lagrange_kernel/test/support/test_repo.ex:7 | prose (test) | `AXONN_DB_*` | platform |  | the package's test repo |
| packages/lagrange_kernel/test/support/test_repo.ex:19 | read (test) | `AXONN_DB_HOST` | platform |  | the package's test repo |
| packages/lagrange_kernel/test/support/test_repo.ex:20 | read (test) | `AXONN_DB_PORT` | platform |  | the package's test repo |
| packages/lagrange_model_access/test/mix/tasks/old_names_upgrade_test.exs:17 | prose (test) | `AXONN_DB_HOST` | tenant |  | fixture for a product's host-side `ops/host/product.env` and ansible lookup; the upgrader must leave it (`:44`, `:91`) |
| packages/lagrange_model_access/test/mix/tasks/old_names_upgrade_test.exs:44 | prose (test) | `AXONN_DB_HOST` | tenant |  | fixture for a product's host-side `ops/host/product.env` and ansible lookup; the upgrader must leave it (`:44`, `:91`) |
| packages/lagrange_model_access/test/mix/tasks/old_names_upgrade_test.exs:77 | read (test) | `AXONN_DB_HOST` | tenant |  | fixture for a product's host-side `ops/host/product.env` and ansible lookup; the upgrader must leave it (`:44`, `:91`) |
| packages/lagrange_model_access/test/mix/tasks/old_names_upgrade_test.exs:91 | assert (test) | `AXONN_DB_HOST` | tenant |  | fixture for a product's host-side `ops/host/product.env` and ansible lookup; the upgrader must leave it (`:44`, `:91`) |
| packages/lagrange_model_access/test/mix/tasks/old_names_upgrade_test.exs:220 | read (test) | `AXONN_DB_HOST` | tenant |  | fixture for a product's host-side `ops/host/product.env` and ansible lookup; the upgrader must leave it (`:44`, `:91`) |
| packages/lagrange_model_access/test/mix/tasks/old_names_upgrade_test.exs:244 | read (test) | `AXONN_DB_HOST` | tenant |  | fixture for a product's host-side `ops/host/product.env` and ansible lookup; the upgrader must leave it (`:44`, `:91`) |
| packages/lagrange_resource/config/config.exs:23 | read | `AXONN_DB_SUPERUSER` | platform |  | the package's test `DATABASE_URL` |
| packages/lagrange_resource/config/config.exs:24 | read | `AXONN_DB_SUPERPASS` | platform |  | the package's test `DATABASE_URL` |
| packages/lagrange_resource/config/config.exs:25 | read | `AXONN_DB_HOST` | platform |  | the package's test `DATABASE_URL` |
| packages/lagrange_resource/config/config.exs:26 | read | `AXONN_DB_PORT` | platform |  | the package's test `DATABASE_URL` |
| packages/lagrange_test_kit/test/lagrange_test_kit/renamed_variables_test.exs:18 | write (test) | `AXONN_DB_HOST` | platform |  | the kit's named test server |
| packages/lagrange_test_kit/test/lagrange_test_kit/renamed_variables_test.exs:29 | write (test) | `AXONN_DB_HOST` | platform |  | the kit's named test server |
| packages/lagrange_test_kit/test/lagrange_test_kit/renamed_variables_test.exs:42 | write (test) | `AXONN_DB_HOST` | platform |  | the kit's named test server |
| packages/lagrange_test_kit/test/lagrange_test_kit/renamed_variables_test.exs:47 | assert (test) | `AXONN_DB_HOST` | platform |  | the kit's named test server |

### Lagrange worktree, not found by the literal grep

These read or write the names through a composed string or a regex.

| file:line | kind | variables | mark | also | evidence |
|---|---|---|---|---|---|
| packages/lagrange_kernel/lib/lagrange/platform_release_database.ex:31 | read | `AXONN_DB_SUPERUSER` | platform | tenant: `apps/axonn/lib/axonn/release.ex:66` | `Lagrange.Env.renamed("DB_SUPERUSER")`; production release code |
| packages/lagrange_kernel/lib/lagrange/platform_release_database.ex:40 | read | `AXONN_DB_SUPERPASS` | platform | tenant: same | `Lagrange.Env.renamed("DB_SUPERPASS", ...)` |
| packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:114 | read | `AXONN_DB_HOST` | platform |  | `renamed(env, "DB_HOST")`, the kit's named test server |
| packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:321 | read | `AXONN_DB_SUPERUSER` | platform |  | `renamed(env, "DB_SUPERUSER")` |
| packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:322 | read | `AXONN_DB_SUPERPASS` | platform |  | `renamed(env, "DB_SUPERPASS")` |
| packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:323 | read | `AXONN_DB_PORT` | platform |  | `renamed(env, "DB_PORT")` after `TEST_DB_PORT` |
| packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:152 | write | `AXONN_DB_HOST` | platform |  | `both("DB_HOST", "localhost")`, the child test VM |
| packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:153 | write | `AXONN_DB_PORT` | platform |  | `both("DB_PORT", port)` |
| packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:154 | write | `AXONN_DB_SUPERUSER` | platform |  | `both("DB_SUPERUSER", "postgres")` |
| packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:155 | write | `AXONN_DB_SUPERPASS` | platform |  | `both("DB_SUPERPASS", "postgres")` |
| packages/lagrange_resource/lib/lagrange/env.ex:64 | mechanism | any `AXONN_<name>` | platform |  | `renamed/2`'s fallback, read "until 2026-12-31" per `:58` |
| packages/lagrange_test_kit/lib/lagrange_test_kit/env.ex:49 | mechanism | any `AXONN_<name>` | platform |  | the kit's `renamed/2` |
| packages/lagrange_test_kit/lib/lagrange_test_kit/env.ex:64 | mechanism | any `AXONN_<name>` | platform |  | the kit's `both/2` |
| packages/lagrange_kernel/lib/lagrange/product/upgrade.ex:52 | regex | `DB_` under `AXONN_` | generated-app | tenant: it also freezes host-side names | `@frozen`, used at `:53`, `:56` |
| ops/baselines/old_names.tsv:4 | regex | `AXONN_(DB\|AI)_\w*` | platform | the row's reason says generated-app contract; the file is platform | allowlist row for `ops/lib/starter.ex`, reason "generated-app contract: deployed apps read these variables" |
| ops/baselines/old_names.tsv:5 | regex | `AXONN_(DB\|AI)_\w*` | generated-app |  | allowlist row for `ops/test/gates/old_names_test.exs`, reason "generated-app contract: deployed apps read these variables" |
| ops/baselines/old_names.tsv:6 | regex | `AXONN_(DB\|AI)_\w*` | generated-app |  | allowlist row for `packages/lagrange_ai/lib/lagrange_ai/gateway.ex`, reason "generated-app contract: deployed apps read these variables" |
| ops/baselines/old_names.tsv:7 | regex | `AXONN_(DB\|AI)_\w*` | generated-app |  | allowlist row for `packages/lagrange_ai/test/chat_test.exs`, reason "generated-app contract: deployed apps read these variables" |
| ops/baselines/old_names.tsv:8 | regex | `AXONN_(DB\|AI)_\w*` | generated-app |  | allowlist row for `packages/lagrange_gen/test/promoted/scaffold_generated_app_tests_on_the_kit/fixtures/old_app.json`, reason "generated-app contract: deployed apps read these variables" |
| ops/baselines/old_names.tsv:9 | regex | `AXONN_(DB\|AI)_\w*` | generated-app |  | allowlist row for `packages/lagrange_hosting/lib/lagrange/hosting/ai_token.ex`, reason "generated-app contract: deployed apps read these variables" |
| ops/baselines/old_names.tsv:10 | regex | `AXONN_(DB\|AI)_\w*` | generated-app |  | allowlist row for `packages/lagrange_hosting/lib/lagrange/hosting/application_env.ex`, reason "generated-app contract: deployed apps read these variables" |
| ops/baselines/old_names.tsv:11 | regex | `AXONN_(DB\|AI)_\w*` | generated-app |  | allowlist row for `packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex`, reason "generated-app contract: deployed apps read these variables" |
| ops/baselines/old_names.tsv:12 | regex | `AXONN_(DB\|AI)_\w*` | generated-app |  | allowlist row for `packages/lagrange_hosting/lib/lagrange/hosting/materialized_app.ex`, reason "generated-app contract: deployed apps read these variables" |
| ops/baselines/old_names.tsv:13 | regex | `AXONN_(DB\|AI)_\w*` | generated-app |  | allowlist row for `packages/lagrange_hosting/test/lagrange/hosting/credentials_test.exs`, reason "generated-app contract: deployed apps read these variables" |
| ops/baselines/old_names.tsv:14 | regex | `AXONN_(DB\|AI)_\w*` | generated-app |  | allowlist row for `packages/lagrange_hosting/test/lagrange/hosting/preview_frame_test.exs`, reason "generated-app contract: deployed apps read these variables" |
| ops/baselines/old_names.tsv:15 | regex | `AXONN_(DB\|AI)_\w*` | generated-app |  | allowlist row for `packages/lagrange_kernel/UPGRADING.md`, reason "generated-app contract: deployed apps read these variables" |
| ops/baselines/old_names.tsv:16 | regex | `AXONN_(DB\|AI)_\w*` | generated-app |  | allowlist row for `packages/lagrange_kernel/lib/mix/tasks/lagrange.db.preflight.ex`, reason "generated-app contract: deployed apps read these variables" |
| ops/baselines/old_names.tsv:17 | regex | `AXONN_(DB\|AI)_\w*` | generated-app |  | allowlist row for `packages/lagrange_kernel/test/mix/tasks/lagrange_db_preflight_test.exs`, reason "generated-app contract: deployed apps read these variables" |
| ops/baselines/old_names.tsv:18 | regex | `AXONN_(DB\|AI)_\w*` | generated-app |  | allowlist row for `packages/lagrange_kernel/test/support/test_repo.ex`, reason "generated-app contract: deployed apps read these variables" |
| ops/baselines/old_names.tsv:19 | regex | `AXONN_(DB\|AI)_\w*` | generated-app |  | allowlist row for `packages/lagrange_model_access/test/mix/tasks/old_names_upgrade_test.exs`, reason "generated-app contract: deployed apps read these variables" |
| ops/baselines/old_names.tsv:20 | regex | `AXONN_(DB\|AI)_\w*` | generated-app |  | allowlist row for `packages/lagrange_resource/config/config.exs`, reason "generated-app contract: deployed apps read these variables" |
| ops/baselines/old_names.tsv:21 | regex | `AXONN_(DB\|AI)_\w*` | generated-app |  | allowlist row for `packages/lagrange_test_kit/test/lagrange_test_kit/renamed_variables_test.exs`, reason "generated-app contract: deployed apps read these variables" |

`ops/lib/tier_lanes.ex:113`, `lagrange_test_kit/tiers.ex:60`, `lagrange_test_kit/service_pin.ex:49`, `lagrange_host/priv/bin/old-names.sh:10` and `lagrange_host/priv/ansible/roles/alerting/tasks/main.yml:37` compose `AXONN_` names too. No `DB_` name was seen in what they are given (`old-names.sh:5-9` lists its names and none is a database name). `tier_lanes.ex`, `tiers.ex`, `service_pin.ex` were checked by grep for `DB_` only.

### Literal at Axonn's pin, gone or changed at the worktree

Axonn runs the pin, so these are its live reads today. 38 lines from `git grep -n AXONN_DB_ e6e5661ff -- packages ops`, not matched by file and text at the worktree. Line numbers are the pin's.

| file:line | kind | variables | mark | also | evidence |
|---|---|---|---|---|---|
| packages/lagrange_gen/lib/lagrange_gen/backend.ex:51 | prose | `AXONN_DB_*` | generated-app |  | the generator's emitted `runtime.exs`, which reads `LAGRANGE_DB_*` at the worktree |
| packages/lagrange_gen/lib/lagrange_gen/backend.ex:132 | read | `AXONN_DB_HOST` | generated-app |  | the generator's emitted `runtime.exs`, which reads `LAGRANGE_DB_*` at the worktree |
| packages/lagrange_gen/lib/lagrange_gen/backend.ex:143 | read | `AXONN_DB_PORT` | generated-app |  | the generator's emitted `runtime.exs`, which reads `LAGRANGE_DB_*` at the worktree |
| packages/lagrange_gen/lib/lagrange_gen/backend.ex:144 | read | `AXONN_DB_NAME` | generated-app |  | the generator's emitted `runtime.exs`, which reads `LAGRANGE_DB_*` at the worktree |
| packages/lagrange_gen/lib/lagrange_gen/backend.ex:145 | read | `AXONN_DB_USER` | generated-app |  | the generator's emitted `runtime.exs`, which reads `LAGRANGE_DB_*` at the worktree |
| packages/lagrange_gen/lib/lagrange_gen/backend.ex:146 | read | `AXONN_DB_PASSWORD` | generated-app |  | the generator's emitted `runtime.exs`, which reads `LAGRANGE_DB_*` at the worktree |
| packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.backend.ex:7 | prose | `AXONN_DB_*` | generated-app |  | the generator's emitted `runtime.exs`, which reads `LAGRANGE_DB_*` at the worktree |
| packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex:10 | prose | `AXONN_DB_` | generated-app |  | the pin's credential module; its writer has only the `AXONN_DB_*` names |
| packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex:30 | prose | `AXONN_DB_*` | generated-app |  | the pin's credential module; its writer has only the `AXONN_DB_*` names |
| packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex:153 | prose | `AXONN_DB_` | generated-app |  | the pin's credential module; its writer has only the `AXONN_DB_*` names |
| packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex:177 | read | `AXONN_DB_` | generated-app |  | the pin's credential module; its writer has only the `AXONN_DB_*` names |
| packages/lagrange_hosting/lib/lagrange/hosting/credentials.ex:286 | prose | `AXONN_DB_HOST` | generated-app |  | the pin's credential module; its writer has only the `AXONN_DB_*` names |
| packages/lagrange_kernel/lib/lagrange/platform_release.ex:13 | prose | `AXONN_DB_SUPERPASS`, `AXONN_DB_SUPERUSER` | platform | tenant: `apps/axonn/lib/axonn/release.ex:66` | the release's bootstrap superuser, on the repo's server |
| packages/lagrange_kernel/lib/lagrange/platform_release.ex:48 | prose | `AXONN_DB_SUPERUSER` | platform | tenant: `apps/axonn/lib/axonn/release.ex:66` | the release's bootstrap superuser, on the repo's server |
| packages/lagrange_kernel/lib/lagrange/platform_release.ex:56 | prose | `AXONN_DB_SUPERUSER` | platform | tenant: `apps/axonn/lib/axonn/release.ex:66` | the release's bootstrap superuser, on the repo's server |
| packages/lagrange_kernel/lib/lagrange/platform_release.ex:72 | prose | `AXONN_DB_SUPERUSER` | platform | tenant: `apps/axonn/lib/axonn/release.ex:66` | the release's bootstrap superuser, on the repo's server |
| packages/lagrange_kernel/lib/lagrange/platform_release_database.ex:23 | prose | `AXONN_DB_SUPERUSER` | platform | tenant: `apps/axonn/lib/axonn/release.ex:66` | the release's bootstrap superuser, on the repo's server |
| packages/lagrange_kernel/lib/lagrange/platform_release_database.ex:31 | read | `AXONN_DB_SUPERUSER` | platform | tenant: `apps/axonn/lib/axonn/release.ex:66` | the release's bootstrap superuser, on the repo's server |
| packages/lagrange_kernel/lib/lagrange/platform_release_database.ex:40 | read | `AXONN_DB_SUPERPASS` | platform | tenant: `apps/axonn/lib/axonn/release.ex:66` | the release's bootstrap superuser, on the repo's server |
| packages/lagrange_kernel/lib/mix/tasks/lagrange.db.preflight.ex:218 | prose | `AXONN_DB_PASS` | platform |  | autostarts the local Postgres |
| packages/lagrange_kernel/lib/mix/tasks/lagrange.db.preflight.ex:221 | prose | `AXONN_DB_HOST`, `AXONN_DB_PORT` | platform |  | autostarts the local Postgres |
| packages/lagrange_kernel/priv/templates/starter/config/test.exs.eex:12 | read | `AXONN_DB_HOST` | platform |  | the starter's test config |
| packages/lagrange_resource/config/config.exs:23 | read | `AXONN_DB_SUPERUSER` | platform |  | the package's test `DATABASE_URL` |
| packages/lagrange_resource/config/config.exs:24 | read | `AXONN_DB_SUPERPASS` | platform |  | the package's test `DATABASE_URL` |
| packages/lagrange_resource/config/config.exs:25 | read | `AXONN_DB_HOST` | platform |  | the package's test `DATABASE_URL` |
| packages/lagrange_resource/config/config.exs:26 | read | `AXONN_DB_PORT` | platform |  | the package's test `DATABASE_URL` |
| packages/lagrange_test_kit/lib/lagrange_test_kit.ex:193 | prose | `AXONN_DB_HOST` | platform |  | the kit's named test server |
| packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:51 | prose | `AXONN_DB_HOST` | platform |  | the kit's named test server |
| packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:72 | prose | `AXONN_DB_HOST` | platform |  | the kit's named test server |
| packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:112 | read | `AXONN_DB_HOST` | platform |  | the kit's named test server |
| packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:137 | prose | `AXONN_DB_*` | platform |  | the kit's named test server |
| packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:148 | write | `AXONN_DB_HOST` | platform |  | the kit's named test server |
| packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:149 | write | `AXONN_DB_PORT` | platform |  | the kit's named test server |
| packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:150 | write | `AXONN_DB_SUPERUSER` | platform |  | the kit's named test server |
| packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:151 | write | `AXONN_DB_SUPERPASS` | platform |  | the kit's named test server |
| packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:319 | read | `AXONN_DB_SUPERUSER` | platform |  | the kit's named test server |
| packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:320 | read | `AXONN_DB_SUPERPASS` | platform |  | the kit's named test server |
| packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:321 | read | `AXONN_DB_PORT` | platform |  | the kit's named test server |
