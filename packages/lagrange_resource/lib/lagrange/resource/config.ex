defmodule Lagrange.Resource.Config do
  @moduledoc false
  # The application environment this package reads; the only module here
  # that reads it directly (`platform/FR-040`).

  @doc false
  # `config :lagrange_resource, Lagrange.Resource.Secrets` (`platform/FR-280`).
  @spec secrets() :: keyword()
  def secrets, do: Lagrange.Config.get_env(:lagrange_resource, Lagrange.Resource.Secrets, [])

  @doc false
  # `config :lagrange_resource, Lagrange.Resource.Invariants` (`platform/FR-128`).
  @spec invariant_sink() :: module() | nil
  def invariant_sink,
    do: Lagrange.Config.get_env(:lagrange_resource, Lagrange.Resource.Invariants, [])[:sink]
end
