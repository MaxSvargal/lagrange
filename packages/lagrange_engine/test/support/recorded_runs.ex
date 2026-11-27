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
  def run(scope, executor_mode, instruction \\ "render the recorded", role \\ :render) do
    {:ok, run} = admit(scope, executor_mode, instruction)

    run = Engine.start_run!(run, %{current_stage: role}, scope: scope)
    {:ok, _stage} = Lagrange.Engine.Test.run_stage(run, role, scope)
    Engine.get_run!(run.id, scope: scope)
  end

  @doc """
  Admits the run without driving it: `{:ok, run}` or the refusal. A `nil`
  mode leaves the mode unsaid; `origin` defaults to `:replay` in replay.
  """
  def admit(scope, executor_mode, instruction \\ "render the recorded", origin \\ nil) do
    tenant_id = Lagrange.Scope.tenant_id(scope)
    project = Generators.project(owner_ref: tenant_id)
    thread = Engine.open_thread!(tenant_id, project.id, %{title: "recorded"}, scope: scope)

    attrs = %{
      tenant_id: tenant_id,
      thread_id: thread.id,
      project_id: project.id,
      pipeline: :reuse_probe,
      route: :reuse_probe,
      instruction: instruction,
      origin: origin || if(executor_mode == :replay, do: :replay, else: :live)
    }

    attrs = if executor_mode, do: Map.put(attrs, :executor_mode, executor_mode), else: attrs
    Engine.admit_run(attrs, scope: scope)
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
