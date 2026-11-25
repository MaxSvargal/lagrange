defmodule Lagrange.Engine.Test.RecordedRuns do
  @moduledoc """
  `Lagrange.Engine.Test.ReusePipeline` runs admitted in an executor mode and
  driven through their counting-tool stage (`engine/FR-614`).
  """

  alias Lagrange.Engine
  alias Lagrange.Engine.Test.Generators

  @doc "A platform admin's scope in the house tenant, the one tenant that records."
  def house_scope do
    {:ok, house} = Lagrange.Tenancy.provision_house_tenant(authorize?: false)
    Lagrange.TestKit.Context.scope_for(house, :platform_admin)
  end

  @doc """
  Admits a `:reuse_probe` run in the scope's tenant with `executor_mode`,
  runs its `:render` stage and answers the run as it stopped.
  """
  def run(scope, executor_mode, instruction \\ "render the recorded") do
    tenant_id = Lagrange.Scope.tenant_id(scope)
    project = Generators.project(owner_ref: tenant_id)
    thread = Engine.open_thread!(tenant_id, project.id, %{title: "recorded"}, scope: scope)

    run =
      %{
        tenant_id: tenant_id,
        thread_id: thread.id,
        project_id: project.id,
        pipeline: :reuse_probe,
        route: :reuse_probe,
        instruction: instruction,
        executor_mode: executor_mode,
        origin: if(executor_mode == :replay, do: :replay, else: :live)
      }
      |> Engine.admit_run!(scope: scope)
      |> Engine.start_run!(%{current_stage: :render}, scope: scope)

    {:ok, _stage} = Lagrange.Engine.Test.run_stage(run, :render, scope)
    Engine.get_run!(run.id, scope: scope)
  end

  @doc "The request keys of the run's executor calls."
  def request_keys(run, scope),
    do: run.id |> Engine.executor_calls!(scope: scope) |> Enum.map(& &1.request_key)

  @doc "The run's terminal event detail, string-keyed, or `nil`."
  def terminal_detail(run, scope) do
    Enum.find_value(Engine.list_events_for_run!(run.id, scope: scope), fn
      %{kind: :terminal, payload: payload} -> payload["detail"] || payload[:detail]
      _other -> nil
    end)
  end
end
