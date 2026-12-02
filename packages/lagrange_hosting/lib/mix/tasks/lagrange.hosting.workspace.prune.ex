defmodule Mix.Tasks.Lagrange.Hosting.Workspace.Prune do
  use Boundary, top_level?: true, check: [in: false, out: false]
  @shortdoc "Lists, and with --yes removes, the old copies a workspace move left"
  @moduledoc """
  Lists the `<workspace>.moved-<YYYY-MM-DD>` copies a workspace move left on
  this host (design D7 of keep-a-sandboxs-workspace-on-its-gateway) that are
  older than `--older-than` days, and removes them only with `--yes`.

      mix lagrange.hosting.workspace.prune --older-than 7d [--root PATH] [--yes]

  `--root` is the tenants root, by default the storage root.
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _args, _invalid} =
      OptionParser.parse(argv, strict: [older_than: :string, root: :string, yes: :boolean])

    days = days(opts[:older_than])
    root = opts[:root] || Lagrange.Storage.Filesystem.root() || Mix.raise("prune: no --root")
    copies = copies(root, days, Date.utc_today())

    for copy <- copies do
      if opts[:yes] do
        {:ok, _} = File.rm_rf(copy)
        Mix.shell().info("removed #{copy}")
      else
        Mix.shell().info(copy)
      end
    end

    unless opts[:yes] or copies == [],
      do: Mix.shell().info("#{length(copies)} copies; nothing removed without --yes")
  end

  @doc "The moved copies under `root` dated more than `days` days before `today`."
  @spec copies(String.t(), non_neg_integer(), Date.t()) :: [String.t()]
  def copies(root, days, today) do
    root
    |> Path.join("*/workspaces/*.moved-*")
    |> Path.wildcard(match_dot: true)
    |> Enum.filter(fn path ->
      case Date.from_iso8601(path |> String.split(".moved-") |> List.last()) do
        {:ok, moved} -> Date.diff(today, moved) > days
        {:error, _} -> false
      end
    end)
    |> Enum.sort()
  end

  defp days(nil), do: Mix.raise("prune: --older-than is required, as 7d")

  defp days(value) do
    case Integer.parse(value) do
      {days, "d"} when days >= 0 -> days
      _ -> Mix.raise("prune: --older-than takes days, as 7d, not #{value}")
    end
  end
end
