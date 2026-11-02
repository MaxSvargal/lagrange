defmodule Lagrange.Engine.Supervisor do
  @moduledoc """
  The engine's processes (`engine/FR-452`): its PubSub, its task supervisor, the prompt
  version cache, the active tenants' cache, the run and stage registries, the stage leases and runner,
  and the role supervisor. The host starts it after Oban.
  """

  use Supervisor

  @spec start_link(keyword()) :: Supervisor.on_start()
  def start_link(opts \\ []), do: Supervisor.start_link(__MODULE__, opts, name: __MODULE__)

  @impl true
  def init(_opts) do
    children = [
      {Phoenix.PubSub, name: Lagrange.Engine.PubSub},
      {Task.Supervisor, name: Lagrange.Engine.TaskSupervisor},
      Lagrange.Engine.Prompt.Versions,
      Lagrange.Engine.Tenants.ActiveCache,
      {Registry, keys: :unique, name: Lagrange.Engine.Runtime},
      {Registry, keys: :unique, name: Lagrange.Engine.StageRunner.Registry},
      Lagrange.Engine.StageLeases,
      Lagrange.Engine.StageRunner,
      {Task.Supervisor, name: Lagrange.Engine.RoleSupervisor}
    ]

    Supervisor.init(children, strategy: :one_for_one)
  end
end
