defmodule Mix.Tasks.Gatehouse.Disk do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Asks whether there is room for a gate run: exits 75 below the floor"
  @moduledoc """
  Reads the free space a run of KIND needs (`testing/FR-1057`) and prints
  `disk: ok` with the free bytes and the floor, exiting 0, or the same
  `environment:` line a gate run prints, exiting 75.

      mix gatehouse.disk            # prepush
      mix gatehouse.disk handback
      mix gatehouse.disk precommit
  """
  use Mix.Task

  alias Gatehouse.Disk

  @kinds %{"precommit" => :precommit, "prepush" => :prepush, "handback" => :handback}

  @impl Mix.Task
  def run(argv) do
    kind =
      case argv do
        [] -> :prepush
        [kind] when is_map_key(@kinds, kind) -> Map.fetch!(@kinds, kind)
        _ -> Mix.raise("usage: mix gatehouse.disk [#{@kinds |> Map.keys() |> Enum.join("|")}]")
      end

    root = Gatehouse.Config.root()

    case Disk.status(kind, root: root) do
      {:environment, :disk, line} ->
        Mix.shell().error(line)
        exit({:shutdown, 75})

      :unreadable ->
        Mix.shell().info("disk: not checked, the free space could not be read")

      :ok ->
        {free, _volume} = Disk.reading(root)

        Mix.shell().info(
          "disk: ok, #{Disk.size(free)} free, floor #{Disk.size(Disk.floor(kind, root))}"
        )
    end
  end
end
