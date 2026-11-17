defmodule Mix.Tasks.Gatehouse.Worktree.Check do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Refuses a worktree whose build lacks a dependency artifact"
  @moduledoc """
  Reads a worktree's `_build/*/lib/*/` links and its native dependencies'
  `priv/` with no `mix` started and exits 1 naming each dependency whose
  link dangles or whose native code has no shared object, with the fix
  (`testing/FR-1327`).

      mix gatehouse.worktree.check [DIR]
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.Warm

  @impl Mix.Task
  def run(argv) do
    dir =
      case argv do
        [] -> Gatehouse.Config.root()
        [dir] -> Path.expand(dir)
        _ -> Mix.raise("usage: mix gatehouse.worktree.check [DIR]")
      end

    case Warm.check(dir) do
      [] ->
        :ok

      findings ->
        Mix.raise(
          "gatehouse.worktree.check: #{dir}\n" <> Enum.join(Warm.describe(findings), "\n")
        )
    end
  end
end
