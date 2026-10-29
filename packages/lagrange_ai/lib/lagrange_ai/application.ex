defmodule LagrangeAi.Application do
  @moduledoc "Starts the processes that own the chat's counts and the fake gateway's state (`design/FR-342`)."

  use Application

  @impl true
  def start(_type, _args) do
    Supervisor.start_link([LagrangeAi.Limiter, LagrangeAi.Fake],
      strategy: :one_for_one,
      name: LagrangeAi.Supervisor
    )
  end
end
