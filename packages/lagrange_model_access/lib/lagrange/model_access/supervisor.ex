defmodule Lagrange.ModelAccess.Supervisor do
  @moduledoc """
  ModelAccess's processes (`model-access/FR-043`): the running image batches'
  registry and the one-off hash of the delegated CLI binary. The host starts
  it after its PubSub and the platform's supervisor.
  """

  use Supervisor

  @spec start_link(keyword()) :: Supervisor.on_start()
  def start_link(opts \\ []), do: Supervisor.start_link(__MODULE__, opts, name: __MODULE__)

  @impl true
  def init(_opts) do
    children = [
      {Registry, keys: :unique, name: Lagrange.ModelAccess.Images.Batch.Registry},
      {Task, &Lagrange.ModelAccess.Cli.Provenance.warm/0}
    ]

    Supervisor.init(children, strategy: :one_for_one)
  end
end
