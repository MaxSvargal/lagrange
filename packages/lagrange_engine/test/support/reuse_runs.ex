defmodule Lagrange.Engine.Test.ReuseRuns do
  @moduledoc "Builds a running run of `Lagrange.Engine.Test.ReusePipeline`."

  alias Lagrange.Engine
  alias Lagrange.Engine.Test.Generators

  @doc "A running `:reuse_probe` run at `start:` (`:render` by default); `mode: :replay` makes it a replay."
  def run!(scope, opts) do
    tenant_id = Lagrange.Scope.tenant_id(scope)
    project = Generators.project(owner_ref: tenant_id)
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
    |> Engine.start_run!(%{current_stage: Keyword.get(opts, :start, :render)}, scope: scope)
  end
end
