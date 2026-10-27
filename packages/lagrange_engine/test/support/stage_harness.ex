defmodule Lagrange.Engine.Test.StageHarness do
  @moduledoc "Runs one stage of `Lagrange.Engine.Test.ReusePipeline` through `Lagrange.Engine.StageExecution` from the calling process (`agents/FR-406`)."

  alias Lagrange.Engine
  alias Lagrange.Engine.Executor
  alias Lagrange.Engine.Key
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Reuse
  alias Lagrange.Engine.Roles.Context
  alias Lagrange.Engine.StageExecution
  alias Lagrange.Engine.Test.Generators

  @doc "A running `:reuse_probe` run; `mode: :replay` makes it a replay."
  def run!(scope, opts) do
    tenant_id = Lagrange.Scope.tenant_id(scope)
    project = Generators.Projects.project(owner_ref: tenant_id)
    thread = Engine.open_thread!(tenant_id, project.id, %{title: "reuse"}, scope: scope)

    %{
      tenant_id: tenant_id,
      thread_id: thread.id,
      project_id: project.id,
      pipeline: :reuse_probe,
      route: :reuse_probe,
      instruction: Keyword.fetch!(opts, :instruction),
      origin: if(Keyword.get(opts, :mode) == :replay, do: :replay, else: :live)
    }
    |> Engine.admit_run!(scope: scope)
    |> Engine.start_run!(%{current_stage: :render}, scope: scope)
  end

  @doc "Begins and executes `role`'s stage of `run`; `retry: true` is a person's retry."
  def run_stage(run, role, scope, opts \\ []) do
    run = Engine.get_run!(run.id, scope: scope)

    attrs = %{
      run_id: run.id,
      role: role,
      pass: nil,
      attempt: 1,
      input: %{"instruction" => run.instruction}
    }

    key = Reuse.stage_key(run, attrs)
    stage = Engine.begin_stage!(Map.put(attrs, :key, key && Key.to_string(key)), scope: scope)

    {:ok, module} = Executor.implementation(Pipelines.for_run(run), {role, nil})
    {:ok, context} = Context.new(run, stage, module)

    _ =
      StageExecution.execute(%{context | resumed?: Keyword.get(opts, :retry, false)}, :created)

    Engine.get_stage(stage.id, scope: scope)
  end
end
