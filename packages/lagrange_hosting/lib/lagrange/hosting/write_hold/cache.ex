defmodule Lagrange.Hosting.WriteHold.Cache do
  @moduledoc "Owns the node's ETS table `Lagrange.Hosting.WriteHold.held?/1` reads (`hosting/FR-1958`)."

  use GenServer

  @doc false
  def start_link(opts) do
    GenServer.start_link(__MODULE__, :ok, Keyword.put_new(opts, :name, __MODULE__))
  end

  @impl true
  def init(:ok) do
    :ets.new(__MODULE__, [:named_table, :public, :set, read_concurrency: true])
    {:ok, :ok}
  end
end
