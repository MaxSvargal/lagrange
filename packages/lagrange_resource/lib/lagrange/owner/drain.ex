defmodule Lagrange.Owner.Drain do
  @moduledoc """
  A long-lived process that serves many tests and releases one when it ends
  (`testing/FR-029`): the test kit calls `drain/1` with the ended test's
  owner instead of stopping the process.
  """
  @moduledoc tier: :extension

  @doc "Finishes and releases what the process holds for `owner`."
  @callback drain(owner :: pid()) :: :ok
end
