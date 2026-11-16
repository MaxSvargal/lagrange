## Context

This is stage 2 of the work started by `let-the-product-word-the-shell`
(stage 1), which adds the product's wording hooks with today's words as
their defaults. See that change's proposal and design for the two seams
the hooks use, `TranscriptPane.Host` and `Panes.label/2`. This change
depends on it, and on Axonn's `take-the-studio-words-from-the-kit`
having landed on the stage 1 pin.


Measured on `origin/main` at the time of writing:

| What | Where | Axonn-only |
|---|---|---|
| Tool sentences, file subjects, shell steps | `wording.ex` lines 45-330 | about 60 msgids |
| Run-event sentences for Axonn kinds | `wording.ex` `sentence/2` | `phase_changed` (6), `proof_passed`, `proof_not_run`, `page_set_bound_raised`, `dropped_acceptance_test`, the "preview" of `run_restored`, `WebFetch` in `tool_withheld` |
| Suggestion actions | `suggestions.ex` `@events`, `label/1` | 4 msgids, 3 event names |
| Composer examples | `composer.ex` `placeholder_tails/0` | 5 msgids |
| Capabilities | `capability_tier.ex` table | page previews, canvas, inspector |
| Settings titles | `settings_layout.ex` `section_title/1` | environments, domains, seo, connected, application-secrets, network, integrations, schedules |
| Build words | `waiting/presenter.ex` `build_label/1` | 5 msgids |
| Slash descriptions | `slash_command_menu.ex` | `new-design`, template save |
| Poster URL | `transcript.ex` | `/gallery/previews/...` |
| Canvas presence and activity | `canvas/agent_presence.ex`, `canvas/agent_cursors.ex`, `live/activity.ex` | used only by Axonn (1, 2 and 2 files) |
| Browser events | `layout.ex`, `rail.ex`, `resize_handle.ex`, `ui/dialog.ex`, `ui/popover.ex`, `new_version_hook.ex` | `axonn:client-state`, `show-modal`, `close-dialog`, `show-popover`, `layer`, `new-version` |
| Response headers | `load_scope.ex`, `bind_organization.ex`, `background_answer.ex`, `organization_controller.ex` | `x-axonn-scope-error`, `binding-error`, `join-error`, `organization-error`, `document` |
| Engine kinds | `run_event.ex` `@kinds` | `:phase_changed`, `:page_set_bound_raised`, `:dropped_acceptance_test` |
| Edge health check | `lagrange_hosting` `routing/caddy_client.ex` | asks `/_axonn/serving` |
| Product health check | Axonn `ops/caddy/Caddyfile:146`, Reelsberry `ops/caddy/Caddyfile:11`, and their serving tests | `health_uri /_axonn/serving` |

The listeners for the kit's browser events live in Axonn
(`assets/js/ui/events.js`, `studio/layout/client_state.js`,
`panel_resize.js`). So renaming them is a contract change across the pin.

## Goals / Non-Goals

**Goals:**
- After this change, the kit holds no Axonn word, and a product that
  supplies nothing gets a shell with generic words (`web-shell/FR-413` to
  `FR-418`).
- Axonn never sees a broken head: the pin bump rewrites its event and
  header names by upgrader.

**Non-Goals:**
- Changing the kit's generic words for engine-owned kinds or harness
  tools, beyond removing the product vocabulary from them.

## Decisions

1. **The harness sentence keeps only harness facts.** The kit keeps the
   per-tool sentences for the harness's own tools (`Read`, `Write`,
   `Edit`, `Bash` with its description, `Glob`, `Grep`, `WebFetch`,
   `WebSearch`, `Task`), with a file named by its base name. `subject/1`'s
   project map (`router.ex`, migrations, `_live.ex` and so on) and
   `step/1`'s command table (`mix compile` and the rest) move to Axonn.
   They describe a Phoenix project Axonn's agent builds, not the harness.


2. **The three product kinds leave the engine's list.** `:phase_changed`,
   `:page_set_bound_raised` and `:dropped_acceptance_test` leave
   `RunEvent`'s `@kinds`. Axonn declares them through the pipeline
   `records` option that stage 1 added, so stored rows stay readable and
   `DeclaredKind` still validates writes. No migration runs.

3. **An upgrader renames the kit's events and headers in the product.**
   `mix lagrange_web_kit.upgrade` is a ref-keyed Igniter task on
   `Lagrange.Product.Upgrade.run/4`, the same as
   `lagrange_kernel.upgrade`. It runs one text rule over `lib`, `assets`,
   `dev` and `test`, matching only the six event names and five header
   names. `mix lagrange.upgrade` already runs every package's
   `<package>.upgrade` that is keyed by ref.
   - Alternative: the kit dispatches both names for a window. Rejected.
     It is a dual path that needs its own removal.
   - Alternative: Axonn edits its listeners by hand. Rejected. A
     hand-edited bump skips the upgraders, and the next product repeats
     the work.

4. **Moved msgids go with their translations.** Axonn's change copies each
   moved msgid's `ru` msgstr from the kit's `priv/gettext/ru` before
   stage 2 deletes it, so no Russian string regresses. Where Axonn already
   holds a different msgstr for the same msgid, Axonn's wins, because the
   msgid now lives in the product.

5. **`guidance` is the platform's section, and `connected` is Axonn's.**
   - `guidance` stays in the kit, with its title. The kernel stores it
     for any product. `Lagrange.Accounts.muted_guidance/1` and
     `set_guidance` hold the preference. The product DSL's `guidance`
     section declares the kinds, and `Lagrange.Product.platform_kinds/0`
     names the platform's own.
   - `connected` is Axonn's. It becomes a product section like
     `application-secrets` and `network`. Its body is drawn only by
     Axonn's `ConnectedRegion` and `ConnectedPane`, from
     `Axonn.Studio.project_connected/2`. That function reads a generated
     application's `Lagrange.Hosting` records: installations, secrets,
     network grants, settings and the Stripe connection. Only Axonn hosts
     generated applications. Reelsberry renders no `SettingsLayout`.

6. **This change moves the remaining writers and probes. The old reads
   keep their window.** The platform already answers `/_lagrange/serving`
   beside the old path (`deployment/FR-121/S1`). It writes the cookies as
   `_<slug>_known` and `_<slug>_passkey`, after reading the old name once
   (`platform/FR-083/S4`). And it offers narration as `mcp__<slug>__say`
   (`model-access/FR-059`). What is left:
   - In stage 2, the upgrader moves each product's `health_uri` and tests
     to `/_lagrange/serving`. The edge route in `caddy_client.ex` checks
     that path too (`deployment/FR-234`). This is safe once the product's
     live release answers the new path, which every pin since
     `standardize-the-product-connection` (2026-11-02) does. A rollback
     to the stage 1 pin answers both.
   - The old reads are deleted by
     `port-the-products-to-the-standard-connection` task 4.6, at the
     window's end on 2026-12-31. These are the plug's `/_axonn` answer,
     the second ask in `release.sh`, `caddy.yml` and
     `product-wait-ready.j2`, and the two cookie reads. That task owns
     their allowlist rows. A second owner here would split them.
   - The stored `mcp__axonn__say` read has no date. For Axonn,
     `narration_tool/0` already equals that name. It can go once no other
     product stores an event under it. Task 2.3 writes that condition
     into the rows' reason.


**Enforcement mechanism.**
- `FR-416` is held by the existing `old_names` rule of `source_rules` in
  `mix precommit`. The kit's `x-axonn-|axonn:` rows in
  `ops/baselines/old_names.tsv` are deleted, so a reintroduced name fails
  with file and line.
- The catalogue clause is held by the `FR-416/S3` test. The existing
  catalogue gate (`Ops.Gates.Runs.catalogues/1`) fails a `.pot` left
  stale after the msgids leave.
- `FR-413` to `FR-415`, `FR-418` and `FR-551` are held by the scenario tests in
  contract.yaml.

**Reuse record.**
- `Lagrange.Product.Upgrade` (`run/4`, its rewrite rules) in
  `lagrange_kernel`. Adopted for the upgrader.
- `Mix.Tasks.LagrangeKernel.Upgrade`. Adopted as the task's template, but
  not extended: the web kit owns its names.
- `Panes.label/2`. Adopted for run-event words.
- `TranscriptPane.Host` and `Host.Bare`. Adopted, extended by one
  optional callback.
- The `old_names` source rule and its allowlist. Adopted as the
  enforcement.
- The check-level `records` in `Pipeline.Dsl.CheckEntity`. Reused as the
  shape of the pipeline-level option. A check cannot carry
  `:phase_changed`, which Axonn's `Design.Phase` writes outside any check.
- `LagrangeWeb.Shell.Vocabulary`. Not adopted. It translates engine enums
  in the kit's domain, which is the opposite of moving words out.

## Risks / Trade-offs

- [Axonn bumps to stage 2 before it supplies the hooks] → It would show
  generic words, not crash. Axonn's change orders its tasks so the
  takeover lands on the stage 1 pin. Stage 2's CHANGELOG entry names the
  hooks a product must answer to keep its words.
- [The upgrader's text rule catches an unrelated string] → The rule lists
  the eleven names exactly, with a word boundary, and `FR-417/S2` pins a
  product event that must survive.
- [A stored `phase_changed` row is read after the kind leaves the engine
  and before a pipeline declares it] → `DeclaredKind` validates writes,
  not reads, and `Port.EventView` answers `:error` for an unknown kind.
  Task 2.4 checks that the transcript then draws the row by its name
  rather than raising. Axonn declares the kinds on the stage 1 pin, so the
  gap does not open in practice.
- [A product bumps to stage 2 while its live release predates
  `/_lagrange/serving`] → The edge would mark the slot down. Both products'
  current pins answer it. The stage 2 CHANGELOG states the precondition.


## Migration Plan

1. Stage 1 (`let-the-product-word-the-shell`) has landed. Axonn and
   Reelsberry bumped with no source change.
2. Axonn ran `take-the-studio-words-from-the-kit` on the stage 1 pin.
3. This change lands in Lagrange. Axonn bumps with `mix lagrange.upgrade`,
   which runs the upgrader. Reelsberry bumps and shows the generic words.

Rollback: this change is one commit range. Reverting it restores the
defaults, and a product pinned to stage 1 is unaffected.
