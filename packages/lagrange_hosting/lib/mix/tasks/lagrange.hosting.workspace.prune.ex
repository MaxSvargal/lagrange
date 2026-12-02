defmodule Mix.Tasks.Lagrange.Hosting.Workspace.Prune do
  use Boundary, top_level?: true, check: [in: false, out: false]
  @shortdoc "Lists, and with --yes removes, the old copies a workspace move left"
  @moduledoc """
  Lists the `<workspace>.moved-<YYYY-MM-DD>` copies a workspace move left
  (`sandbox/FR-1561`, design D7) that are older than `--older-than` days, and
  removes them only with `--yes`.

      mix lagrange.hosting.workspace.prune --older-than 7d [--root PATH] [--yes]
      mix lagrange.hosting.workspace.prune --older-than 7d --gateways [--host NAME] [--yes]

  Without `--gateways` it scans the tenants root of the host it runs on,
  `--root` or by default the storage root. With `--gateways` it runs
  `Lagrange.Hosting.Beam.WorkspaceMove.prune/2` on the serving node through
  `mix host.eval`, which reaches the platform host and every remote gateway
  with a ready link.
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _args, _invalid} =
      OptionParser.parse(argv,
        strict: [
          older_than: :string,
          root: :string,
          yes: :boolean,
          gateways: :boolean,
          host: :string
        ]
      )

    days = days(opts[:older_than])

    if opts[:gateways] do
      Mix.Task.run("host.eval", host(opts) ++ ["-e", gateways_code(days, opts[:yes] || false)])
    else
      here(opts, days)
    end
  end

  defp here(opts, days) do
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
    {:ok, copies} = Lagrange.Storage.Backend.Local.moved_copies(root, days, today, false)
    copies
  end

  @doc false
  def gateways_code(days, yes?) do
    "for {host, copies} <- Lagrange.Hosting.Beam.WorkspaceMove.prune(#{days}, yes: #{yes?}), " <>
      "do: IO.puts(\"\#{host}: \#{inspect(copies)}\")"
  end

  defp host(opts), do: if(opts[:host], do: ["--host", opts[:host]], else: [])

  defp days(nil), do: Mix.raise("prune: --older-than is required, as 7d")

  defp days(value) do
    case Integer.parse(value) do
      {days, "d"} when days >= 0 -> days
      _ -> Mix.raise("prune: --older-than takes days, as 7d, not #{value}")
    end
  end
end
