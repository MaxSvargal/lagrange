defmodule Lagrange.Engine.Prompt.Boundary do
  @moduledoc """
  The note every confined launch's system prompt ends with: where the child
  may write, and that anything else is refused. Platform text, locked in code
  and the same for every run (`agents/FR-294`, `model-access/FR-021`).

  Path-free: it names `$TMPDIR`, never the run's path, so every run's system
  prompt is the same and the provider caches it (`agents/FR-279`).
  """

  @statement "Your writable scratch directory is the one `$TMPDIR` names. Write " <>
               "temporary files there, not to /tmp or any other absolute path. " <>
               "This run is confined: a path outside your working directory and " <>
               "that scratch directory is refused by the operating system, and " <>
               "retrying it or moving it elsewhere will be refused the same way."

  @spec statement() :: String.t()
  def statement, do: @statement
end
