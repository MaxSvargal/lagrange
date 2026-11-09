defmodule Mix.Tasks.Gatehouse.Lanes.Prune do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Removes lane worktrees the base holds and that are clean"
  @moduledoc """
  Removes each linked worktree whose work the base holds and that has no
  uncommitted file (`testing/FR-1060`), then its branch if git sees it
  merged. Keeps and names the rest with the reason. `--dry-run` removes
  nothing. Prints the free bytes before and after; exits 0 when git refuses
  a removal.

      mix gatehouse.lanes.prune --dry-run
      mix gatehouse.lanes.prune
  """
  use Mix.Task

  alias Gatehouse.{Config, Disk, Worktrees}

  @impl Mix.Task
  def run(argv) do
    {opts, _rest} = OptionParser.parse!(argv, strict: [dry_run: :boolean])
    dry? = Keyword.get(opts, :dry_run, false)
    root = Config.root()
    before = free(root)

    freed =
      root
      |> Worktrees.plan()
      |> Enum.map(&report(root, &1, &1.verdict, dry?))
      |> Enum.sum()

    verb = if dry?, do: "would free", else: "freed"

    Mix.shell().info("#{verb} #{Disk.size(freed)}")

    if dry?,
      do: Mix.shell().info("free: #{before}"),
      else: Mix.shell().info("free: #{before} before, #{free(root)} after")
  end

  defp report(_root, entry, {:keep, reason}, _dry?) do
    Mix.shell().info("keep #{entry.path}: #{reason}")
    0
  end

  defp report(_root, entry, :remove, true) do
    bytes = size(entry.path)
    Mix.shell().info("would remove #{entry.path} (#{Disk.size(bytes)})")
    bytes
  end

  defp report(root, entry, :remove, false) do
    bytes = size(entry.path)

    case Worktrees.remove(root, entry) do
      {:ok, branch} ->
        Mix.shell().info(
          "removed #{entry.path} (#{Disk.size(bytes)})" <>
            if(branch == :branch_kept and entry.branch,
              do: "; branch #{entry.branch} kept",
              else: ""
            )
        )

        bytes

      {:refused, message} ->
        Mix.shell().info("kept #{entry.path}: git refused: #{message}")
        0
    end
  end

  defp size(path) do
    case System.cmd("du", ["-sk", path], stderr_to_stdout: true) do
      {out, 0} -> out |> String.split() |> hd() |> String.to_integer() |> Kernel.*(1024)
      _ -> 0
    end
  end

  defp free(root) do
    case Disk.reading(root) do
      {bytes, _volume} -> Disk.size(bytes)
      nil -> "unknown"
    end
  end
end
