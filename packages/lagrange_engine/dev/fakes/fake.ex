defmodule Lagrange.Fake do
  @moduledoc """
  The contract a scriptable port fake keeps, for the engine kit and
  `Lagrange.Examples.Fakes` alike (`verification/FR-007`). A script, a reset
  and the call log belong to the calling test: its process and the
  processes whose `$callers` lead back to it.
  """

  use Boundary, top_level?: true, check: [in: false, out: false]

  @doc "Scripts the answers under `key` for the calling test."
  @callback script(key :: term(), script :: term()) :: :ok

  @doc "Clears what the calling test scripted and logged, and nothing another test did."
  @callback reset() :: :ok

  @doc "What the calling test's code asked under `key`, in order."
  @callback calls(key :: term()) :: [term()]
end
