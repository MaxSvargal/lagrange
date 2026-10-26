defmodule Mix.Tasks.Gatehouse.Openspec.Lock do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Fails when a living requirement disagrees with its obligation lock row"
  @moduledoc """
  Fails when a living requirement's normative sentences or scenarios differ
  from its row in the `lock:` file of `openspec:`, when a requirement has no
  row, or when a row names none (`verification/FR-072`).

      mix gatehouse.openspec.lock
      mix gatehouse.openspec.lock --write   # rewrite the lock from the specs
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.ObligationLock

  @impl Mix.Task
  def run(argv) do
    root = Gatehouse.Config.root()
    if "--write" in argv, do: ObligationLock.write(root)

    case ObligationLock.findings(root) do
      [] ->
        Mix.shell().info("obligation lock: every requirement matches its row")

      found ->
        Mix.raise(
          "obligation lock:\n" <>
            Enum.map_join(found, "\n", &("  " <> Gatehouse.Finding.describe(&1))) <>
            "\nFix: restore the obligation, or run `mix gatehouse.openspec.lock --write` in the same commit when the change means it"
        )
    end
  end
end
