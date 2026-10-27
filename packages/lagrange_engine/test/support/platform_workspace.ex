defmodule Lagrange.Engine.Test.PlatformWorkspace do
  @moduledoc """
  `Lagrange.Engine.Workspace` for the data case's tests: projects are rows of
  the platform's standalone project, which the engine's records point at;
  every other call is the workspace fake's.
  """
  @behaviour Lagrange.Engine.Workspace

  alias Lagrange.Engine.Workspace.Fake
  alias Lagrange.Platform.Standalone.Project

  @owned [project: 1, create_project: 3]

  for {name, arity} <- Lagrange.Engine.Workspace.behaviour_info(:callbacks),
      {name, arity} not in @owned do
    args = Macro.generate_arguments(arity, __MODULE__)
    @impl true
    defdelegate unquote(name)(unquote_splicing(args)), to: Fake
  end

  @impl true
  def project(id), do: Ash.get(Project, id, authorize?: false)

  @impl true
  def create_project(tenant_id, name, _opts) do
    Project
    |> Ash.Changeset.for_create(:create, %{owner_ref: tenant_id, name: name})
    |> Ash.create(authorize?: false)
  end
end
