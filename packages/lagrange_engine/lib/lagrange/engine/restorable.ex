defmodule Lagrange.Engine.Restorable do
  @moduledoc """
  What the engine asks the product when it gives a failed run's preview back
  (`agents/FR-335`), declared as its pipeline's `lifecycle restore`. Every
  callback is optional. `run` is the engine's run row.
  """
  @moduledoc tier: :extension
  @doc "The migration versions the run's backend has applied."
  @callback applied(run :: struct()) :: [String.t()]

  @doc "Rolls back `versions`, the ones the run added."
  @callback unwind(run :: struct(), versions :: [String.t()]) :: :ok | {:error, String.t()}

  @doc "The last failures the failed run's work reported, as text."
  @callback failures(run :: struct()) :: String.t()

  @optional_callbacks applied: 1, unwind: 2, failures: 1
end
