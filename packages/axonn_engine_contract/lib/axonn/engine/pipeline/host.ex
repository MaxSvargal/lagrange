defmodule Axonn.Engine.Pipeline.Host do
  @moduledoc """
  What the engine running the pipelines tells their verifiers, configured as
  `config :axonn_engine_contract, host: module` (`agents/FR-440`). Without a
  host, the checks that need one are skipped.
  """

  @doc "Every cause a run can end with."
  @callback terminal_causes() :: [atom()]

  @doc "The names of the configured effort ladders."
  @callback effort_ladders() :: [atom()]

  @doc """
  The configured host: `:loaded` takes it only when it is already loaded,
  so a declaration still compiling never waits on it; `:compiled` compiles
  it first.
  """
  @spec fetch(:loaded | :compiled) :: {:ok, module()} | :none
  def fetch(mode) do
    case Application.get_env(:axonn_engine_contract, :host) do
      module when is_atom(module) and module != nil -> ready(module, mode)
      _none -> :none
    end
  end

  defp ready(module, :loaded), do: if(Code.ensure_loaded?(module), do: {:ok, module}, else: :none)

  defp ready(module, :compiled) do
    case Code.ensure_compiled(module) do
      {:module, ^module} -> {:ok, module}
      {:error, _reason} -> :none
    end
  end
end
