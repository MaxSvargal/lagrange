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
    which raises for an effect the outbox holds per tenant (`platform/FR-140`).
    `mix lagrange.upgrade` runs it. When it cannot finish, it names each place by
    file and line, writes nothing and exits non-zero (`platform/FR-090`).

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Upgrades a product across the kernel's renames"

    use Igniter.Mix.Task

    alias Lagrange.Product.Upgrade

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
         ]}
      ]
    end

    defp notice_domain_joining(igniter) do
      igniter
      |> Upgrade.notice_calls(
        {Lagrange.Accounts.DomainJoining, :offers_for, 1},
        @domain_joining_answer
      )
      |> Upgrade.notice_calls({Lagrange.Accounts.DomainJoining, :join, 2}, @domain_joining_answer)
    end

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
