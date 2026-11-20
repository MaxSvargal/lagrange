defmodule Mix.Tasks.Gatehouse.Lanes.Prune do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Removes lane worktrees the base holds and that are clean"
  @moduledoc """
  Removes each linked worktree whose work the base holds and that has no
  uncommitted file (`testing/FR-1060`), then its branch if git sees it
  merged. Keeps and names the rest with the reason. `--dry-run` removes
  nothing. Prints the free bytes before and after; exits 0 when git refuses
  a removal. A landing, `mix gatehouse.lane.new` under disk pressure and the
  seat's daily run call the same prune (`Gatehouse.Worktrees.Prune`).

      mix gatehouse.lanes.prune --dry-run
      mix gatehouse.lanes.prune
  """
  use Mix.Task

  alias Gatehouse.{Config, Disk, Worktrees.Prune}

  @impl Mix.Task
  def run(argv) do
    {opts, _rest} = OptionParser.parse!(argv, strict: [dry_run: :boolean])
    dry? = Keyword.get(opts, :dry_run, false)
    root = Config.root()
    before = free(root)

    %{freed: freed} = Prune.run(root, dry_run: dry?)

    verb = if dry?, do: "would free", else: "freed"

    Mix.shell().info("#{verb} #{Disk.size(freed)}")

    if dry?,
      do: Mix.shell().info("free: #{before}"),
      else: Mix.shell().info("free: #{before} before, #{free(root)} after")
  end

  defp free(root) do
    case Disk.reading(root) do
      {bytes, _volume} -> Disk.size(bytes)
      nil -> "unknown"
    end
  end
end
