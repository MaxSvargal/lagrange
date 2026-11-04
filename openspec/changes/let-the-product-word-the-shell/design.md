## Context

See proposal.md for why. The kit already has two places where a product
words the transcript. `TranscriptPane.Host` is read from config at
runtime, and gives the template, addressee labels and the "answered here"
words. `Panes.label/2` asks the registered panes for a keyed word, and
Axonn's `DesignVariantReply` answers `{:harness_subtype, _}`,
`{:carry_on, _}`, `{:revision, _, _}` and `{:revision_uncarried, _}`
through it. Everything this change moves is a value the kit hard-codes
next to one of those two seams, or a component attr the kit fills
itself.

Measured on `origin/main` at the time of writing:

| What | Where | Axonn-only |
|---|---|---|
| Tool sentences, file subjects, shell steps | `wording.ex` lines 45-330 | about 60 msgids |
| Run-event sentences for Axonn kinds | `wording.ex` `sentence/2` | `phase_changed` (6), `proof_passed`, `proof_not_run`, `page_set_bound_raised`, `dropped_acceptance_test`, the "preview" of `run_restored`, `WebFetch` in `tool_withheld` |
| Suggestion actions | `suggestions.ex` `@events`, `label/1` | 4 msgids, 3 event names |
| Composer examples | `composer.ex` `placeholder_tails/0` | 5 msgids |
| Capabilities | `capability_tier.ex` table | page previews, canvas, inspector |
| Settings titles | `settings_layout.ex` `section_title/1` | environments, domains, seo, application-secrets, network, integrations, schedules |
| Build words | `waiting/presenter.ex` `build_label/1` | 5 msgids |
| Slash descriptions | `slash_command_menu.ex` | `new-design`, template save |
| Poster URL | `transcript.ex` | `/gallery/previews/...` |
| Canvas presence and activity | `canvas/agent_presence.ex`, `canvas/agent_cursors.ex`, `live/activity.ex` | used only by Axonn (1, 2 and 2 files) |
| Browser events | `layout.ex`, `rail.ex`, `resize_handle.ex`, `ui/dialog.ex`, `ui/popover.ex`, `new_version_hook.ex` | `axonn:client-state`, `show-modal`, `close-dialog`, `show-popover`, `layer`, `new-version` |
| Response headers | `load_scope.ex`, `bind_organization.ex`, `background_answer.ex`, `organization_controller.ex` | `x-axonn-scope-error`, `binding-error`, `join-error`, `organization-error`, `document` |
| Engine kinds | `run_event.ex` `@kinds` | `:phase_changed`, `:page_set_bound_raised`, `:dropped_acceptance_test` |

The listeners for the kit's browser events live in Axonn
(`assets/js/ui/events.js`, `studio/layout/client_state.js`,
`panel_resize.js`). So renaming them is a contract change across the pin.
Reelsberry uses none of these.

## Goals / Non-Goals

**Goals:**
- After stage 2, the kit holds no Axonn word, and a product that supplies
  nothing gets a shell with generic words (`web-shell/FR-412` to
  `FR-416`).
- Axonn never sees a broken head: stage 1 changes nothing for it, and the
  stage 2 pin bump rewrites its event and header names by upgrader.

**Non-Goals:**
- One unified wording callback. See Decision 1.
- Changing the kit's generic words for engine-owned kinds or harness
  tools, beyond removing the product vocabulary from them.

## Decisions

1. **Reuse the two seams the kit has. Do not add a wording framework.**
   - Tool calls get `c:Host.tool_wording/2`, optional. The kit's
     `Wording.tool_sentence/2` is reached from places that hold no panes,
     and Host is config-global.
   - Run events use the key `{:run_event, kind, payload}` on the existing
     `Panes.label/2`. `Transcript` already passes `@panes` into
     `run_sentence/3`, and Axonn already answers keys there.
   - The rest are attrs on the component that draws them, filled by the
     product's LiveView. They already reach the component as assigns.
   - Alternative: one `c:Host.wording(key)` callback for all of it.
     Rejected for now. It would move Axonn's working `Panes.label/1`
     answers for no reader-visible gain, and the freeze intent favours the
     smallest new surface.

2. **Stage 1 defaults are today's values.** Each new attr defaults to the
   kit's current words, and `tool_wording/2` and the `{:run_event, ...}`
   key fall through to the current `described/2` and `sentence/2`. Stage 2
   deletes the defaults and the Axonn clauses, in one wave
   (migrate-callers-then-delete). There is no dual path after stage 2.

3. **The harness sentence keeps only harness facts.** The kit keeps the
   per-tool sentences for the harness's own tools (`Read`, `Write`,
   `Edit`, `Bash` with its description, `Glob`, `Grep`, `WebFetch`,
   `WebSearch`, `Task`), with a file named by its base name. `subject/1`'s
   project map (`router.ex`, migrations, `_live.ex` and so on) and
   `step/1`'s command table (`mix compile` and the rest) move to Axonn.
   They describe a Phoenix project Axonn's agent builds, not the harness.

4. **Lane, not designer.** The transcript turn's `:designer` key becomes
   `:lane`, and `AgentPresence.tone/2` becomes `LagrangeWeb.Shell.Lanes.tone/2`
   (the six tones are the shell's). `Transcript` is its only caller once
   presence leaves. The rest of `AgentPresence` (`derive/4`, the `Coder`
   presence) moves to Axonn with `AgentCursors` and `Live.Activity`.

5. **Product kinds are declared by the product's pipeline.** A pipeline
   gets a `records` option, a list of kinds, unioned in
   `Pipelines.Read` with its checks' `records`. `RunEvent.kinds/0` is
   unchanged in shape, and `DeclaredKind` still validates at runtime, so
   no migration runs and stored rows stay readable. The option lands in
   stage 1. The three kinds leave `@kinds` in stage 2, after Axonn
   declares them.

6. **An upgrader renames the kit's events and headers in the product.**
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

7. **Moved msgids go with their translations.** Axonn's change copies each
   moved msgid's `ru` msgstr from the kit's `priv/gettext/ru` before
   stage 2 deletes it, so no Russian string regresses.

**Enforcement mechanism.**
- `FR-416` is held by the existing `old_names` rule of `source_rules` in
  `mix precommit`. The kit's `x-axonn-|axonn:` rows in
  `ops/baselines/old_names.tsv` are deleted, so a reintroduced name fails
  with file and line.
- The catalogue clause is held by the `FR-416/S3` test. The existing
  catalogue gate (`Ops.Gates.Runs.catalogues/1`) fails a `.pot` left
  stale after the msgids leave.
- `FR-412` to `FR-415` and `FR-549` are held by the scenario tests in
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
  Task 5.2 checks that the transcript then draws the row by its name
  rather than raising. Axonn declares the kinds on the stage 1 pin, so the
  gap does not open in practice.
- [Two seams for product words, Host and Panes] → Recorded in Decision 1.
  If a third kind of word appears, fold both into one keyed Host callback
  then.

## Migration Plan

1. Stage 1 lands in Lagrange (tasks 1 to 3). Axonn and Reelsberry bump
   with no source change.
2. Axonn runs `take-the-studio-words-from-the-kit` on the stage 1 pin.
3. Stage 2 lands in Lagrange (tasks 4 to 6). Axonn bumps with
   `mix lagrange.upgrade`, which runs the upgrader. Reelsberry bumps and
   shows the generic words.

Rollback: each stage is one commit range. Reverting stage 2 restores the
defaults, and a product pinned to stage 1 is unaffected.
