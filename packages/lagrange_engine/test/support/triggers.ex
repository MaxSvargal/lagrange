defmodule Lagrange.Engine.Test.Triggers do
  @moduledoc """
  Drives a declared `AshOban` trigger's worker directly: its scheduler is
  compiled only with a `scheduler_cron`, and the engine's triggers declare none.
  """

  @doc "Enqueues one worker job for `record` under `trigger_name`, without draining."
  def enqueue_trigger!(record, trigger_name, opts \\ []) do
    record
    |> AshOban.build_trigger(trigger_name, opts)
    |> Oban.insert!()
  end

  @doc "Enqueues one job per record under `trigger_name`, then drains `:trigger_convergence` once."
  def run_trigger!(records_or_record, trigger_name, opts \\ [])

  def run_trigger!(records, trigger_name, opts) when is_list(records) do
    Enum.each(records, &enqueue_trigger!(&1, trigger_name, opts))
    drain!()
  end

  def run_trigger!(record, trigger_name, opts) do
    run_trigger!([record], trigger_name, opts)
  end

  @doc "Drains `:trigger_convergence` once, scheduled jobs included."
  def drain!(opts \\ []) do
    Oban.drain_queue(Keyword.merge([queue: :trigger_convergence, with_scheduled: true], opts))
  end

  @doc """
  Enqueues one job per matching record and active tenant on `resource`'s
  `trigger_name`, in the scheduler's order: `for_read/4`, then `set_tenant/2`.
  """
  def fan_out_trigger!(resource, trigger_name, opts \\ []) do
    trigger = AshOban.Info.oban_trigger(resource, trigger_name)
    {:ok, {list_tenants_mod, list_opts}} = AshOban.Info.oban_list_tenants(resource)
    tenants = list_tenants_mod.list_tenants(list_opts)

    for tenant <- tenants do
      resource
      |> Ash.Query.for_read(trigger.read_action, %{}, authorize?: false)
      |> Ash.Query.set_tenant(tenant)
      |> Ash.stream!(authorize?: false)
      |> Stream.each(fn record ->
        record
        |> AshOban.build_trigger(trigger, Keyword.put(opts, :tenant, tenant))
        |> Oban.insert!()
      end)
      |> Stream.run()
    end

    :ok
  end
end
