## Context

See proposal.md for why. This is stage 1; stage 2 is `drop-the-axonn-defaults-from-the-shell`. The kit already has two places where a product
words the transcript. `TranscriptPane.Host` is read from config at
runtime, and gives the template, addressee labels and the "answered here"
words. `Panes.label/2` asks the registered panes for a keyed word, and
Axonn's `DesignVariantReply` answers `{:harness_subtype, _}`,
`{:carry_on, _}`, `{:revision, _, _}` and `{:revision_uncarried, _}`
through it. Everything this change moves is a value the kit hard-codes
next to one of those two seams, or a component attr the kit fills
itself.
Measured on `origin/main` at the time of writing, the stage 1 rows:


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

Browser events, response headers, the engine's closed kind list and the
health check path are stage 2's and are measured in its design.

## Goals / Non-Goals

**Goals:**
- A product can word its tool calls, its run events, its suggestions,
  composer examples, slash commands, template posters, capabilities,
  settings sections and build steps itself (`web-shell/FR-413` to
  `FR-415` and `FR-418`), and declare the run-event kinds its pipeline
  records (`engine/FR-551`).
- Axonn never sees a changed head: every hook defaults to today's value.

**Non-Goals:**
- One unified wording callback. See Decision 1.
- Removing any default or Axonn part. Stage 2 does it.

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
   - Host and Panes stay two hooks. Both seams already exist, and Axonn
     already implements both.
   - Alternative: one `c:Host.wording(key)` callback for all of it.
     Rejected. It would add a behaviour that no caller needs, and move
     Axonn's working `Panes.label/1` answers for no gain a reader sees.

2. **Stage 1 defaults are today's values.** Each new attr defaults to the
   kit's current words, and `tool_wording/2` and the `{:run_event, ...}`
   key fall through to the current `described/2` and `sentence/2`. Stage 2
   deletes the defaults and the Axonn clauses, in one wave
   (migrate-callers-then-delete). There is no dual path after stage 2.

3. **Lane, not designer.** The transcript turn's `:designer` key becomes
   `:lane`, and `AgentPresence.tone/2` becomes `LagrangeWeb.Shell.Lanes.tone/2`
   (the six tones are the shell's). `Transcript` is its only caller once
   presence leaves. The rest of `AgentPresence` (`derive/4`, the `Coder`
   presence) moves to Axonn with `AgentCursors` and `Live.Activity`.

4. **Product kinds are declared by the product's pipeline.** A pipeline
   gets a `records` option, a list of kinds, unioned in
   `Pipelines.Read` with its checks' `records`. `RunEvent.kinds/0` is
   unchanged in shape, and `DeclaredKind` still validates at runtime, so
   no migration runs and stored rows stay readable. The option lands in
   stage 1. The three kinds leave `@kinds` in stage 2, after Axonn
   declares them.


**Enforcement mechanism.**
- `FR-413` to `FR-415`, `FR-418` and `FR-551` are held by the scenario
  tests in contract.yaml. Each task states its fault injection and the
  test that catches it.

**Reuse record.**
- `Panes.label/2`. Adopted for run-event words.
- `TranscriptPane.Host` and `Host.Bare`. Adopted, extended by one
  optional callback.
- The check-level `records` in `Pipeline.Dsl.CheckEntity`. Reused as the
  shape of the pipeline-level option. A check cannot carry
  `:phase_changed`, which Axonn's `Design.Phase` writes outside any check.
- `LagrangeWeb.Shell.Vocabulary`. Not adopted. It translates engine enums
  in the kit's domain, which is the opposite of moving words out.

## Risks / Trade-offs

- [A default hides a product's missing hook] Stage 1 shows today's words
  when a product passes nothing, so a product cannot tell it forgot. Stage 2
  shows generic words instead, and its CHANGELOG names the hooks.
- [An explicit empty value is read as unset] The attrs treat `nil` as
  unset and the empty list or string as a value. `FR-414/S2` to `S4` and
  `FR-415/S1` and `S3` pass the empty value to pin it.

## Migration Plan

1. This change lands in Lagrange. Axonn and Reelsberry bump with no source
   change.
2. Axonn runs `take-the-studio-words-from-the-kit` on this pin.
3. Stage 2 (`drop-the-axonn-defaults-from-the-shell`) lands after that.

Rollback: this change is one commit range, and reverting it removes only
hooks no product depends on until step 2.
