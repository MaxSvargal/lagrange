defmodule AxonnAi.Application do
  @moduledoc "Starts the processes that own the chat's counts and the fake gateway's state (`design/FR-342`)."

  use Application

  @impl true
  def start(_type, _args) do
    Supervisor.start_link([AxonnAi.Limiter, AxonnAi.Fake], strategy: :one_for_one, name: AxonnAi.Supervisor)
  end
end
