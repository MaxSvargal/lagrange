if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeKernel.Upgrade do
    use Boundary, classify_to: Lagrange.Platform.Release
    @example "mix lagrange_kernel.upgrade 46e28e52 e10b9f07"
    @moduledoc """
    Moves a product across the kernel's renames between two framework refs
    (`platform/FR-075`): `Lagrange.Effects` and its modules become
    `Lagrange.Outbox`, and `config :lagrange_platform, :tenant_content_domains`,
    which the registered extensions now derive, goes. A product on
    `lagrange.exs` moves to `lagrange/1` in `mix.exs`, with its package
    config inlined and its test migrations from
    `LagrangeTestKit.migration_paths/0` (`platform/FR-079`). The product's copy of the
    framework's `axonn` names takes their `lagrange` names (`platform/FR-080`).
    Its `services.env` keeps only the lines that override the framework's
    (`deployment/FR-053`), a notice names any product file that shadows the
    generated `lagrange_pin`, and a product with a generated host playbook gates
    it in `mix precommit`. An `extensions` section names the default
    extensions it omits in `leaves_out` (`platform/FR-072`). The product moves to the one
    connection: `Lagrange.Product.Upgrade.Connection` holds what that rewrites.
    A dependency on the removed `lagrange_platform` becomes one on each package it
    re-exported that the `mix.exs` does not list yet (`platform/FR-125`).
    A run signal goes through `Lagrange.Engine.Port.AgentRuns.signal/4`
    (`engine/FR-547`), and from the flow entry on through
    `Lagrange.Engine.Flow.signal/4`, with the engine's stage product, run
    environment and clock calls on their own modules, and a reference to the
    runner, the stage worker, admission or the request refusal on `Flow` and
    `Port.AgentRuns`, a match on the refusal's `reason` reading `detail`
    (`engine/FR-574`). A notice names each call of `Lagrange.Outbox.recorded?/2`,
    which raises for an effect the outbox holds per tenant (`platform/FR-140`),
    and each run of `:change_password` whose actor is not the person it
    changes, which the action now refuses (`accounts/FR-068`).
    `mix lagrange.upgrade` runs it. When it cannot finish, it names each place by
    file and line, writes nothing and exits non-zero (`platform/FR-090`).

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Upgrades a product across the kernel's renames"

    use Igniter.Mix.Task

    alias Lagrange.Product.Upgrade

    @shell_moved [
      LagrangeWeb.Shell.BudgetGate,
      LagrangeWeb.Shell.Canvas,
      LagrangeWeb.Shell.Canvas.AgentCursors,
      LagrangeWeb.Shell.CapabilityTier,
      LagrangeWeb.Shell.Chat,
      LagrangeWeb.Shell.Composer,
      LagrangeWeb.Shell.Gate,
      LagrangeWeb.Shell.Guide,
      LagrangeWeb.Shell.Header,
      LagrangeWeb.Shell.LandingArrangement,
      LagrangeWeb.Shell.Layout,
      LagrangeWeb.Shell.Live,
      LagrangeWeb.Shell.Live.CapabilityTier,
      LagrangeWeb.Shell.Live.ErrorPane,
      LagrangeWeb.Shell.Live.RailPane,
      LagrangeWeb.Shell.Live.TranscriptPane,
      LagrangeWeb.Shell.Live.TranscriptPane.Host,
      LagrangeWeb.Shell.Pane,
      LagrangeWeb.Shell.Panes,
      LagrangeWeb.Shell.Plan,
      LagrangeWeb.Shell.ProjectArrangement,
      LagrangeWeb.Shell.Rail,
      LagrangeWeb.Shell.Rail.Presenter,
      LagrangeWeb.Shell.ResizeHandle,
      LagrangeWeb.Shell.Settings.Members,
      LagrangeWeb.Shell.Settings.Notifications,
      LagrangeWeb.Shell.SettingsCard,
      LagrangeWeb.Shell.SettingsLayout,
      LagrangeWeb.Shell.State,
      LagrangeWeb.Shell.Suggestions,
      LagrangeWeb.Shell.Tiers,
      LagrangeWeb.Shell.Transcript.Presenter,
      LagrangeWeb.Shell.Type,
      LagrangeWeb.Shell.Vocabulary,
      LagrangeWeb.Shell.Waiting,
      LagrangeWeb.Shell.Wording,
      LagrangeWeb.Shell.WorkspaceViews
    ]
    @shell_moved_answer "the web kit no longer ships it (`web-shell/FR-444`); keep a copy in the product"

    @web_kit_names [
      {LagrangeWeb.Shell.Router, LagrangeWeb.Router},
      {LagrangeWeb.Shell.Hooks, LagrangeWeb.Hooks},
      {LagrangeWeb.Shell.Live.RunFeed, LagrangeWeb.RunFeed}
    ]

    @migration_classifier [
      {Lagrange.Hosting.Publish.MigrationClassifier, Lagrange.Platform.MigrationClassifier}
    ]

    @outbox [
      {Lagrange.Effects.Outbox, Lagrange.Outbox},
      {Lagrange.Effects.Workers.RunEffect, Lagrange.Outbox.Workers.RunEffect},
      {Lagrange.Effects.Run, Lagrange.Outbox.Run},
      {Lagrange.Effects.Attempt, Lagrange.Outbox.Attempt},
      {Lagrange.Effects.Changes.EnqueueAttempt, Lagrange.Outbox.Changes.EnqueueAttempt},
      {Lagrange.Effects, Lagrange.Outbox}
    ]

    @signal {Lagrange.Engine, :signal, 4}
    @facade_signal {Lagrange.Engine.Port.AgentRuns, :signal}
    @facade_signal_answers "it also answers `{:error, %Refused{reason: :run_finished}}` for a run " <>
                             "already over, where the old call answered `:ok` (`engine/FR-547`, `engine/FR-572`)"

    @engine_entries [
      {{Lagrange.Engine, :signal, 4}, {Lagrange.Engine.Flow, :signal},
       "it refuses with `{:error, %Lagrange.Engine.Port.AgentRuns.Refused{}}`, a run " <>
         "already over with `reason: :run_finished` (`engine/FR-574`)"},
      {{Lagrange.Engine, :stage_product, 2}, {Lagrange.Engine.StageProducts, :get}},
      {{Lagrange.Engine, :load_stage_products, 1}, {Lagrange.Engine.StageProducts, :load}},
      {{Lagrange.Engine, :stage_products_of, 2}, {Lagrange.Engine.StageProducts, :of}},
      {{Lagrange.Engine, :run_environment_id, 1},
       {Lagrange.Engine.RunWorkspace, :environment_id}},
      {{Lagrange.Engine, :now, 0}, {Lagrange.Engine.Clock, :now}}
    ]

    @engine_entries_covers [
      "fun Lagrange.Engine.signal/4",
      "fun Lagrange.Engine.stage_product/2",
      "fun Lagrange.Engine.load_stage_products/1",
      "fun Lagrange.Engine.stage_products_of/2",
      "fun Lagrange.Engine.run_environment_id/1",
      "fun Lagrange.Engine.now/0"
    ]
    @run_internal_calls [
      {{Lagrange.Engine.Flow.Runner, :start, 3}, {Lagrange.Engine.Flow, :start},
       "it refuses with `{:error, %Lagrange.Engine.Port.AgentRuns.Refused{}}` (`engine/FR-574`)"},
      {{Lagrange.Engine.Workers.StageWorker, :enqueue, 2},
       {Lagrange.Engine.Port.AgentRuns, :enqueue_stage}},
      {{Lagrange.Engine.Workers.StageWorker, :enqueue, 3},
       {Lagrange.Engine.Port.AgentRuns, :enqueue_stage}},
      {{Lagrange.Engine.Workers.StageWorker, :enqueue, 4},
       {Lagrange.Engine.Port.AgentRuns, :enqueue_stage}},
      {{Lagrange.Engine.Admission, :claim, 2}, {Lagrange.Engine.Port.AgentRuns, :claim_slot}},
      {{Lagrange.Engine.Admission, :occupy, 2}, {Lagrange.Engine.Port.AgentRuns, :occupy_slot}},
      {{Lagrange.Engine.Admission, :open, 2}, {Lagrange.Engine.Port.AgentRuns, :slots}}
    ]

    @run_internal_modules [
      {Lagrange.Engine.Workers.StageWorker,
       quote(do: Lagrange.Engine.Port.AgentRuns.stage_worker())},
      {Lagrange.Engine.Flow.Runner, quote(do: Lagrange.Engine.Flow.worker())},
      {Lagrange.Engine.Admission, nil},
      {Lagrange.Engine.Run.Request.Refused, quote(do: Lagrange.Engine.Port.AgentRuns.Refused)}
    ]

    @recorded {Lagrange.Outbox, :recorded?, 2}
    @recorded_answer "an effect the outbox holds per tenant now raises here; pass the tenant " <>
                       "the effect ran under, `recorded?(effect, key, tenant_id)` (`platform/FR-140`)"

    @recorded_callback {Lagrange.Resource.Effects.Outbox, :recorded?, 2}
    @recorded_callback_answer "the callback is `recorded?(effect, key, tenant_id)` now, `nil` for a " <>
                                "platform effect; answer for that tenant only (`platform/FR-140`)"

    @domain_joining_answer "email-domain joining is gone; remove the call, a person joins by invitation"

    @payments_using_answer "pass the account's options to the call instead: " <>
                             "`PaymentProviders.Provider.apply_with(provider, function, args, " <>
                             "provider.config(credentials))` (`platform/FR-362`)"

    @public_replacements [
      {{Lagrange.Product.Info, :channels, 1}, {Lagrange.Product, :channels, [[all: true]]}},
      {{Lagrange.Platform.Release.Template, :files, 0},
       {Lagrange.Platform.Release, :template_files}}
    ]

    @verify_answer "call `Lagrange.Platform.verify/0`, which answers the failures, `[]` when the " <>
                     "release can boot, where this call raised"

    @reconcile_answer "enqueue the sweep with `Lagrange.Engine.Runs.reconcile/1`, which takes " <>
                        "the same job options"
    @change_password_calls [
      {{Ash.Changeset, :for_update, 2}, :argument},
      {{Ash.Changeset, :for_update, 3}, :argument},
      {{Ash.Changeset, :for_update, 4}, :argument},
      {{Ash, :update, 2}, :option},
      {{Ash, :update, 3}, :option},
      {{Ash, :update!, 2}, :option},
      {{Ash, :update!, 3}, :option}
    ]
    @change_password_answer "`:change_password` now refuses every actor but the person whose " <>
                              "password it changes; pass that person as `actor:`, or send them " <>
                              "a reset mail (`accounts/FR-068`)"

    @impl Mix.Task
    def run(argv) do
      if super(argv) == :issues, do: exit({:shutdown, 1})
    end

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task),
      do: %Igniter.Mix.Task.Info{group: :lagrange, example: @example, positional: [:from, :to]}

    @impl Igniter.Mix.Task
    def supports_umbrella?, do: true

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      %{from: from, to: to} = igniter.args.positional
      checkout = Lagrange.Env.get("LAGRANGE_PATH")
      Upgrade.run(igniter, from, to, steps(checkout, from, to), checkout)
    end

    @doc false
    @spec steps(Path.t() | nil, String.t(), String.t()) :: [tuple()]
    def steps(checkout, from, to) do
      [
        {"111f386b", &Upgrade.rename(&1, @outbox),
         covers: [
           "module Lagrange.Effects",
           "module Lagrange.Effects.Attempt",
           "module Lagrange.Effects.Changes.EnqueueAttempt",
           "module Lagrange.Effects.Outbox",
           "module Lagrange.Effects.Run",
           "module Lagrange.Effects.Workers.RunEffect"
         ]},
        {"daff7330", &Upgrade.remove_config(&1, :tenant_content_domains)},
        {"cd5f4856", &Lagrange.Product.Upgrade.Layout.migrate/1},
        {"aedf3ef4", &Upgrade.rename_old_names(&1, checkout, to)},
        {"5416057e", &Upgrade.drop_framework_pins(&1, checkout, from, to)},
        {"5416057e", &Upgrade.notice_pin_shadows/1},
        {"cd5f4856", &Upgrade.gate_host_playbook/1},
        {"3d575dda", &Upgrade.leave_out_defaults/1},
        {"c0a75341", &Upgrade.declare_locales/1},
        {"c0a75341", &Upgrade.rename(&1, @web_kit_names),
         covers: [
           "callback LagrangeWeb.Shell.Live.RunFeed.handle_feed/2",
           "fun LagrangeWeb.Shell.Hooks.hooks/1",
           "fun LagrangeWeb.Shell.Hooks.on_mount/4",
           "fun LagrangeWeb.Shell.Hooks.session/1",
           "fun LagrangeWeb.Shell.Live.RunFeed.follow/2",
           "fun LagrangeWeb.Shell.Live.RunFeed.follow/3",
           "fun LagrangeWeb.Shell.Live.RunFeed.follow_topic/3",
           "fun LagrangeWeb.Shell.Live.RunFeed.unfollow/1",
           "module LagrangeWeb.Shell.Hooks",
           "module LagrangeWeb.Shell.Live.RunFeed",
           "module LagrangeWeb.Shell.Router"
         ]},
        {"c0a75341", &Upgrade.notice_modules(&1, @shell_moved, @shell_moved_answer),
         covers: [
           "callback LagrangeWeb.Shell.Live.TranscriptPane.Host.addressee_of/1",
           "callback LagrangeWeb.Shell.Live.TranscriptPane.Host.answer/1",
           "callback LagrangeWeb.Shell.Live.TranscriptPane.Host.answered_here/1",
           "callback LagrangeWeb.Shell.Live.TranscriptPane.Host.design_names/1",
           "callback LagrangeWeb.Shell.Live.TranscriptPane.Host.directives/3",
           "callback LagrangeWeb.Shell.Live.TranscriptPane.Host.encode/1",
           "callback LagrangeWeb.Shell.Live.TranscriptPane.Host.follow/3",
           "callback LagrangeWeb.Shell.Live.TranscriptPane.Host.held_assets/2",
           "callback LagrangeWeb.Shell.Live.TranscriptPane.Host.label/2",
           "callback LagrangeWeb.Shell.Live.TranscriptPane.Host.revisions/2",
           "callback LagrangeWeb.Shell.Live.TranscriptPane.Host.send_anyway/1",
           "callback LagrangeWeb.Shell.Live.TranscriptPane.Host.template/3",
           "callback LagrangeWeb.Shell.Live.TranscriptPane.Host.tracked/1",
           "callback LagrangeWeb.Shell.Live.panes/0",
           "callback LagrangeWeb.Shell.Pane.label/1",
           "callback LagrangeWeb.Shell.Pane.notice/1",
           "callback LagrangeWeb.Shell.Pane.render/1",
           "event [:lagrange, :web, :capability_tier, :changed]",
           "event [:lagrange, :web, :capability_tier, :established]",
           "fun LagrangeWeb.Shell.BudgetGate.render/1",
           "fun LagrangeWeb.Shell.Canvas.AgentCursors.agent_cursors/1",
           "fun LagrangeWeb.Shell.Canvas.canvas/1",
           "fun LagrangeWeb.Shell.CapabilityTier.available?/2",
           "fun LagrangeWeb.Shell.CapabilityTier.capabilities/0",
           "fun LagrangeWeb.Shell.CapabilityTier.capability_tier/1",
           "fun LagrangeWeb.Shell.CapabilityTier.editing_threshold_px/0",
           "fun LagrangeWeb.Shell.CapabilityTier.events/0",
           "fun LagrangeWeb.Shell.CapabilityTier.for_width/1",
           "fun LagrangeWeb.Shell.CapabilityTier.metrics/0",
           "fun LagrangeWeb.Shell.CapabilityTier.tier_statement/1",
           "fun LagrangeWeb.Shell.CapabilityTier.unavailable/1",
           "fun LagrangeWeb.Shell.CapabilityTier.viewport_reporter/1",
           "fun LagrangeWeb.Shell.Chat.chat/1",
           "fun LagrangeWeb.Shell.Chat.frame/1",
           "fun LagrangeWeb.Shell.Composer.composer/1",
           "fun LagrangeWeb.Shell.Gate.gate/1",
           "fun LagrangeWeb.Shell.Gate.registered/1",
           "fun LagrangeWeb.Shell.Guide.host/1",
           "fun LagrangeWeb.Shell.Guide.id/1",
           "fun LagrangeWeb.Shell.Guide.panel/1",
           "fun LagrangeWeb.Shell.Header.header/1",
           "fun LagrangeWeb.Shell.LandingArrangement.landing_arrangement/1",
           "fun LagrangeWeb.Shell.Layout.layout/1",
           "fun LagrangeWeb.Shell.Live.CapabilityTier.assign_tier/2",
           "fun LagrangeWeb.Shell.Live.CapabilityTier.on_mount/4",
           "fun LagrangeWeb.Shell.Live.ErrorPane.bucket/0",
           "fun LagrangeWeb.Shell.Live.ErrorPane.flush/1",
           "fun LagrangeWeb.Shell.Live.ErrorPane.handle_event/3",
           "fun LagrangeWeb.Shell.Live.ErrorPane.handle_info/2",
           "fun LagrangeWeb.Shell.Live.ErrorPane.init/2",
           "fun LagrangeWeb.Shell.Live.RailPane.init/1",
           "fun LagrangeWeb.Shell.Live.TranscriptPane.Host.configured/0",
           "fun LagrangeWeb.Shell.Live.TranscriptPane.attach/2",
           "fun LagrangeWeb.Shell.Live.TranscriptPane.directives/1",
           "fun LagrangeWeb.Shell.Live.TranscriptPane.feed/2",
           "fun LagrangeWeb.Shell.Live.TranscriptPane.handle_event/3",
           "fun LagrangeWeb.Shell.Live.TranscriptPane.handle_info/2",
           "fun LagrangeWeb.Shell.Live.TranscriptPane.init/1",
           "fun LagrangeWeb.Shell.Live.TranscriptPane.note/3",
           "fun LagrangeWeb.Shell.Live.TranscriptPane.note/4",
           "fun LagrangeWeb.Shell.Live.TranscriptPane.peek/2",
           "fun LagrangeWeb.Shell.Live.TranscriptPane.prompt/2",
           "fun LagrangeWeb.Shell.Live.TranscriptPane.recorded_file/2",
           "fun LagrangeWeb.Shell.Live.TranscriptPane.retrack/1",
           "fun LagrangeWeb.Shell.Live.TranscriptPane.revisions/1",
           "fun LagrangeWeb.Shell.Live.TranscriptPane.revisions/2",
           "fun LagrangeWeb.Shell.Live.TranscriptPane.sending/2",
           "fun LagrangeWeb.Shell.Live.TranscriptPane.settle_actions/1",
           "fun LagrangeWeb.Shell.Live.TranscriptPane.settled/1",
           "fun LagrangeWeb.Shell.Live.TranscriptPane.track/2",
           "fun LagrangeWeb.Shell.Pane.draw/2",
           "fun LagrangeWeb.Shell.Pane.missing/2",
           "fun LagrangeWeb.Shell.Panes.artifact/2",
           "fun LagrangeWeb.Shell.Panes.ask/2",
           "fun LagrangeWeb.Shell.Panes.label/2",
           "fun LagrangeWeb.Shell.Panes.new!/1",
           "fun LagrangeWeb.Shell.Panes.notice/2",
           "fun LagrangeWeb.Shell.Plan.checklist/1",
           "fun LagrangeWeb.Shell.Plan.fold/2",
           "fun LagrangeWeb.Shell.Plan.new/0",
           "fun LagrangeWeb.Shell.Plan.plan_pin/1",
           "fun LagrangeWeb.Shell.Plan.read/1",
           "fun LagrangeWeb.Shell.Plan.readable_keys/0",
           "fun LagrangeWeb.Shell.ProjectArrangement.project_arrangement/1",
           "fun LagrangeWeb.Shell.Rail.Presenter.fork_source/2",
           "fun LagrangeWeb.Shell.Rail.Presenter.new_session_draft/2",
           "fun LagrangeWeb.Shell.Rail.Presenter.ordered_projects/1",
           "fun LagrangeWeb.Shell.Rail.Presenter.ordered_sessions/1",
           "fun LagrangeWeb.Shell.Rail.Presenter.project_label/2",
           "fun LagrangeWeb.Shell.Rail.Presenter.session_label/1",
           "fun LagrangeWeb.Shell.Rail.Presenter.untitled/0",
           "fun LagrangeWeb.Shell.Rail.rail/1",
           "fun LagrangeWeb.Shell.Rail.rail_collapse_trigger/1",
           "fun LagrangeWeb.Shell.Rail.rail_expand_trigger/1",
           "fun LagrangeWeb.Shell.Rail.rail_overlay_trigger/1",
           "fun LagrangeWeb.Shell.Rail.sessions_nav/1",
           "fun LagrangeWeb.Shell.ResizeHandle.resize_handle/1",
           "fun LagrangeWeb.Shell.Settings.Members.member_identity/1",
           "fun LagrangeWeb.Shell.Settings.Members.members/1",
           "fun LagrangeWeb.Shell.Settings.Members.removal_confirmation/2",
           "fun LagrangeWeb.Shell.Settings.Members.remove_label/2",
           "fun LagrangeWeb.Shell.Settings.Notifications.notifications/1",
           "fun LagrangeWeb.Shell.SettingsCard.control_id/2",
           "fun LagrangeWeb.Shell.SettingsCard.notification_control/2",
           "fun LagrangeWeb.Shell.SettingsCard.partly_built_statement/2",
           "fun LagrangeWeb.Shell.SettingsCard.resolve_controls/2",
           "fun LagrangeWeb.Shell.SettingsCard.settings_card/1",
           "fun LagrangeWeb.Shell.SettingsCard.settings_control/1",
           "fun LagrangeWeb.Shell.SettingsCard.settings_row/1",
           "fun LagrangeWeb.Shell.SettingsCard.settings_section/1",
           "fun LagrangeWeb.Shell.SettingsCard.statement_for/1",
           "fun LagrangeWeb.Shell.SettingsCard.unbuilt_control?/1",
           "fun LagrangeWeb.Shell.SettingsLayout.section_title/1",
           "fun LagrangeWeb.Shell.SettingsLayout.settings_layout/1",
           "fun LagrangeWeb.Shell.State.determinate/1",
           "fun LagrangeWeb.Shell.State.determinate/2",
           "fun LagrangeWeb.Shell.State.failure/1",
           "fun LagrangeWeb.Shell.State.state_compact/1",
           "fun LagrangeWeb.Shell.State.state_dot/1",
           "fun LagrangeWeb.Shell.State.state_indicator/1",
           "fun LagrangeWeb.Shell.State.states/0",
           "fun LagrangeWeb.Shell.State.surfaces/0",
           "fun LagrangeWeb.Shell.State.unavailable/1",
           "fun LagrangeWeb.Shell.State.view/2",
           "fun LagrangeWeb.Shell.State.words/1",
           "fun LagrangeWeb.Shell.Suggestions.label/1",
           "fun LagrangeWeb.Shell.Suggestions.suggestions/1",
           "fun LagrangeWeb.Shell.Tiers.at/2",
           "fun LagrangeWeb.Shell.Tiers.checked_widths/0",
           "fun LagrangeWeb.Shell.Tiers.min_width/1",
           "fun LagrangeWeb.Shell.Tiers.region_column/0",
           "fun LagrangeWeb.Shell.Transcript.Presenter.changed_rows/1",
           "fun LagrangeWeb.Shell.Transcript.Presenter.ended?/1",
           "fun LagrangeWeb.Shell.Transcript.Presenter.ended?/2",
           "fun LagrangeWeb.Shell.Transcript.Presenter.fold/1",
           "fun LagrangeWeb.Shell.Transcript.Presenter.fold/2",
           "fun LagrangeWeb.Shell.Transcript.Presenter.fold/3",
           "fun LagrangeWeb.Shell.Transcript.Presenter.fold/4",
           "fun LagrangeWeb.Shell.Transcript.Presenter.fold/5",
           "fun LagrangeWeb.Shell.Transcript.Presenter.fold/6",
           "fun LagrangeWeb.Shell.Transcript.Presenter.fold/7",
           "fun LagrangeWeb.Shell.Transcript.Presenter.fold/8",
           "fun LagrangeWeb.Shell.Transcript.Presenter.fold_tail/2",
           "fun LagrangeWeb.Shell.Transcript.Presenter.folded/1",
           "fun LagrangeWeb.Shell.Transcript.Presenter.header/1",
           "fun LagrangeWeb.Shell.Transcript.Presenter.held/1",
           "fun LagrangeWeb.Shell.Transcript.Presenter.held_refolded/1",
           "fun LagrangeWeb.Shell.Transcript.Presenter.redrawn_turn/2",
           "fun LagrangeWeb.Shell.Transcript.Presenter.refolded_at/1",
           "fun LagrangeWeb.Shell.Transcript.Presenter.refolded_from/1",
           "fun LagrangeWeb.Shell.Transcript.Presenter.turn_count/1",
           "fun LagrangeWeb.Shell.Transcript.Presenter.turn_rows/1",
           "fun LagrangeWeb.Shell.Transcript.Presenter.turn_rows/2",
           "fun LagrangeWeb.Shell.Transcript.Presenter.waiting_lines/1",
           "fun LagrangeWeb.Shell.Transcript.Presenter.waiting_lines/2",
           "fun LagrangeWeb.Shell.Type.at/1",
           "fun LagrangeWeb.Shell.Vocabulary.label/2",
           "fun LagrangeWeb.Shell.Vocabulary.phrase/1",
           "fun LagrangeWeb.Shell.Waiting.label/0",
           "fun LagrangeWeb.Shell.Waiting.waiting/1",
           "fun LagrangeWeb.Shell.Wording.cause_sentence/1",
           "fun LagrangeWeb.Shell.Wording.display_path/1",
           "fun LagrangeWeb.Shell.Wording.display_path/2",
           "fun LagrangeWeb.Shell.Wording.humanise/1",
           "fun LagrangeWeb.Shell.Wording.narration?/1",
           "fun LagrangeWeb.Shell.Wording.narration_text/1",
           "fun LagrangeWeb.Shell.Wording.narration_tool/0",
           "fun LagrangeWeb.Shell.Wording.project_path/1",
           "fun LagrangeWeb.Shell.Wording.project_path/2",
           "fun LagrangeWeb.Shell.Wording.relative/2",
           "fun LagrangeWeb.Shell.Wording.run_sentence/2",
           "fun LagrangeWeb.Shell.Wording.run_sentence/3",
           "fun LagrangeWeb.Shell.Wording.subject/1",
           "fun LagrangeWeb.Shell.Wording.tool_command/2",
           "fun LagrangeWeb.Shell.Wording.tool_command/3",
           "fun LagrangeWeb.Shell.Wording.tool_file/2",
           "fun LagrangeWeb.Shell.Wording.tool_group_sentence/1",
           "fun LagrangeWeb.Shell.Wording.tool_sentence/2",
           "fun LagrangeWeb.Shell.Wording.tool_subject/2",
           "fun LagrangeWeb.Shell.Wording.unbranded/1",
           "fun LagrangeWeb.Shell.WorkspaceViews.workspace_views/1",
           "module LagrangeWeb.Shell.BudgetGate",
           "module LagrangeWeb.Shell.Canvas",
           "module LagrangeWeb.Shell.Canvas.AgentCursors",
           "module LagrangeWeb.Shell.CapabilityTier",
           "module LagrangeWeb.Shell.Chat",
           "module LagrangeWeb.Shell.Composer",
           "module LagrangeWeb.Shell.Gate",
           "module LagrangeWeb.Shell.Guide",
           "module LagrangeWeb.Shell.Header",
           "module LagrangeWeb.Shell.LandingArrangement",
           "module LagrangeWeb.Shell.Layout",
           "module LagrangeWeb.Shell.Live",
           "module LagrangeWeb.Shell.Live.CapabilityTier",
           "module LagrangeWeb.Shell.Live.ErrorPane",
           "module LagrangeWeb.Shell.Live.RailPane",
           "module LagrangeWeb.Shell.Live.TranscriptPane",
           "module LagrangeWeb.Shell.Live.TranscriptPane.Host",
           "module LagrangeWeb.Shell.Pane",
           "module LagrangeWeb.Shell.Panes",
           "module LagrangeWeb.Shell.Plan",
           "module LagrangeWeb.Shell.ProjectArrangement",
           "module LagrangeWeb.Shell.Rail",
           "module LagrangeWeb.Shell.Rail.Presenter",
           "module LagrangeWeb.Shell.ResizeHandle",
           "module LagrangeWeb.Shell.Settings.Members",
           "module LagrangeWeb.Shell.Settings.Notifications",
           "module LagrangeWeb.Shell.SettingsCard",
           "module LagrangeWeb.Shell.SettingsLayout",
           "module LagrangeWeb.Shell.State",
           "module LagrangeWeb.Shell.Suggestions",
           "module LagrangeWeb.Shell.Tiers",
           "module LagrangeWeb.Shell.Transcript.Presenter",
           "module LagrangeWeb.Shell.Type",
           "module LagrangeWeb.Shell.Vocabulary",
           "module LagrangeWeb.Shell.Waiting",
           "module LagrangeWeb.Shell.Wording",
           "module LagrangeWeb.Shell.WorkspaceViews"
         ]},
        {"e44ff055", &Lagrange.Product.Upgrade.Connection.migrate/1},
        {"ad5d4a39", &Lagrange.Product.Upgrade.RootPin.migrate/1},
        {"e656de72", &Upgrade.gate_restated_deps/1},
        {"63757e74", &Upgrade.replace_removed_packages/1},
        {"97cf762b", &move_run_internals/1},
        {"a554d337", &move_engine_entries/1, covers: @engine_entries_covers},
        {"2917ace1", &Upgrade.rename_call(&1, @signal, @facade_signal, @facade_signal_answers),
         covers: ["fun Lagrange.Engine.signal/4"]},
        {"177a49a6", &Upgrade.gate_encapsulated/1},
        {"19b587ea", &Upgrade.fetch_locked/1},
        {"8292ced0", &Upgrade.notice_calls(&1, @recorded, @recorded_answer)},
        {"8292ced0", &Upgrade.notice_callbacks(&1, @recorded_callback, @recorded_callback_answer),
         covers: ["callback Lagrange.Resource.Effects.Outbox.recorded?/2"]},
        {"223de52c", &notice_domain_joining/1,
         covers: [
           "fun Lagrange.Accounts.EmailDomainClaim.join_label/0",
           "fun Lagrange.Accounts.EmailDomainClaim.join_name/1",
           "module Lagrange.Accounts.EmailDomainClaim",
           "fun Lagrange.Hosting.Routing.Verification.attempt/1",
           "fun LagrangeWeb.OrganizationController.join/2",
           "fun LagrangeWeb.OrganizationHTML.join_offers/1",
           "fun Lagrange.Platform.TestSupport.Generators.Accounts.domain_offer/0"
         ]},
        {"6abd493d", &Upgrade.runtime_deps_env/1},
        {"5fb2a127", &Lagrange.Product.Upgrade.AppDeps.migrate/1},
        {"b3e57c84", &name_public_replacements/1,
         covers: [
           "fun Lagrange.Product.Info.channels/1",
           "fun Lagrange.Platform.Release.Template.files/0"
         ]},
        {"55e301e1", &notice_payments_using/1,
         covers: [
           "fun LagrangePayments.Provider.using/3",
           "fun LagrangePayments.Provider.using/4"
         ]},
        {"87ac5b07", &Upgrade.rename(&1, @migration_classifier),
         covers: ["module Lagrange.Hosting.Publish.MigrationClassifier"]},
        {"56969b97", &notice_change_password/1}
      ]
    end

    defp notice_payments_using(igniter) do
      for arity <- [3, 4], reduce: igniter do
        igniter ->
          Upgrade.notice_calls(
            igniter,
            {LagrangePayments.Provider, :using, arity},
            @payments_using_answer
          )
      end
    end

    defp notice_domain_joining(igniter) do
      igniter
      |> Upgrade.notice_calls(
        {Lagrange.Accounts.DomainJoining, :offers_for, 1},
        @domain_joining_answer
      )
      |> Upgrade.notice_calls({Lagrange.Accounts.DomainJoining, :join, 2}, @domain_joining_answer)
    end

    defp name_public_replacements(igniter) do
      igniter =
        Enum.reduce(@public_replacements, igniter, fn {old, new}, igniter ->
          Upgrade.rename_call(igniter, old, new)
        end)

      igniter =
        Upgrade.notice_calls(
          igniter,
          {Lagrange.Platform.Application, :verify!, 0},
          @verify_answer
        )

      for arity <- [1, 2], reduce: igniter do
        igniter ->
          Upgrade.notice_calls(
            igniter,
            {Lagrange.Engine.Workers.RunReconcileWorker, :new, arity},
            @reconcile_answer
          )
      end
    end

    defp notice_change_password(igniter),
      do:
        Enum.reduce(@change_password_calls, igniter, fn {call, action_at}, igniter ->
          Upgrade.notice_calls(
            igniter,
            call,
            @change_password_answer,
            &changes_another?(&1, action_at)
          )
        end)

    defp changes_another?([record, action | rest], :argument),
      do: literal(action) == :change_password and actor(Enum.at(rest, 1)) != plain(record)

    defp changes_another?([record | rest], :option) do
      options = List.last(rest)

      literal(option(options, :action)) == :change_password and
        actor(options) != plain(record)
    end

    defp changes_another?(_args, _action_at), do: false

    defp actor(options), do: options |> option(:actor) |> plain()

    defp option(options, key) do
      case literal(options) do
        pairs when is_list(pairs) ->
          Enum.find_value(pairs, &pair_value(&1, key))

        _other ->
          nil
      end
    end

    defp pair_value({:|, _, [head, _tail]}, key), do: pair_value(head, key)

    defp pair_value(pair, key) do
      case literal(pair) do
        {name, value} -> if literal(name) == key, do: value
        _other -> nil
      end
    end

    defp literal({:__block__, _, [value]}), do: value
    defp literal(node), do: node

    defp plain(nil), do: nil
    defp plain(node), do: Sourceror.strip_meta(node)

    defp move_run_internals(igniter) do
      igniter =
        Enum.reduce(@run_internal_calls, igniter, fn
          {old, new, answers}, igniter -> Upgrade.rename_call(igniter, old, new, answers)
          {old, new}, igniter -> Upgrade.rename_call(igniter, old, new)
        end)

      igniter =
        Upgrade.rename_struct_field(
          igniter,
          Lagrange.Engine.Run.Request.Refused,
          :reason,
          :detail
        )

      Enum.reduce(@run_internal_modules, igniter, fn {module, replacement}, igniter ->
        Upgrade.retarget_module(igniter, module, replacement)
      end)
    end

    defp move_engine_entries(igniter),
      do:
        Enum.reduce(@engine_entries, igniter, fn
          {old, new, answers}, igniter -> Upgrade.rename_call(igniter, old, new, answers)
          {old, new}, igniter -> Upgrade.rename_call(igniter, old, new)
        end)
  end
end
