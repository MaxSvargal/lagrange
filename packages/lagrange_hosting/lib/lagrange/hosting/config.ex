defmodule Lagrange.Hosting.Config do
  @moduledoc """
  Hosting's configuration read in one place. `config :lagrange_hosting,
  Lagrange.Hosting.StartGate` holds `limit:`, the sandbox and application
  starts one node runs at once (3), and `memory_floor_mb:`, the available
  host memory below which no start begins (none) (`sandbox/FR-313`).
  """

  @app :lagrange_hosting
  @start_limit 3

  @doc "The start gate's `limit` and `memory_floor_mb`."
  @spec start_gate() :: %{limit: pos_integer(), memory_floor_mb: pos_integer() | nil}
  def start_gate do
    settings = Lagrange.Config.get_env(@app, Lagrange.Hosting.StartGate, [])

    %{
      limit: Keyword.get(settings, :limit) || @start_limit,
      memory_floor_mb: Keyword.get(settings, :memory_floor_mb)
    }
  end
end
