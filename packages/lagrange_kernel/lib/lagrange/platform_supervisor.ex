defmodule Lagrange.Platform.Supervisor do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  The platform's processes (`platform/FR-010`): its task supervisor, the
  confirmation-link handoff table and metering's period sums table. The host starts it after its repo, PubSub and Oban.
  """

  use Supervisor

  @spec start_link(keyword()) :: Supervisor.on_start()
  def start_link(opts \\ []), do: Supervisor.start_link(__MODULE__, opts, name: __MODULE__)

  @impl true
  def init(_opts) do
    children = [
      {Task.Supervisor, name: Lagrange.Platform.TaskSupervisor},
      Lagrange.Accounts.ConfirmationLinkHandoff,
      Lagrange.Metering
    ]

    Supervisor.init(children, strategy: :one_for_one)
  end
end
