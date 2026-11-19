defmodule Mix.Tasks.Host.ServeLink do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Prints a served row's entry link from the loop host"
  @moduledoc """
  Prints the entry link of a row the loop host serves (`deployment/FR-404`): it runs
  `sudo -n /usr/local/sbin/lagrange-serve --link NAME` on the loop host over ssh, NAME the row's
  serve name (`serve.name`, else ROW; either names the row), and prints its output. The link sets the row's entry cookie, so a browser that shows no basic-auth prompt
  opens the staging; treat it like the password it is derived from.

      mix host.serve_link ROW [--host NAME]

  A row the inventory does not serve, a row name that is no account name, or an unknown option
  stops before any connection. The link is printed only, never written to a report.
  """
  use Mix.Task

  @account ~r/\A[a-z_][a-z0-9_-]{0,31}\z/
  @script "/usr/local/sbin/lagrange-serve"

  @impl Mix.Task
  def run(argv), do: run(argv, [])

  @doc false
  def run(argv, deps) do
    row = row(argv)
    {opts, _, _} = OptionParser.parse(argv, strict: [host: :string])
    root = File.cwd!()
    config = LagrangeHost.load(root)
    row = serving!(config, root, row)

    case LagrangeHost.Remote.run(
           config,
           root,
           opts[:host],
           ["sudo", "-n", @script, "--link", row],
           deps
         ) do
      {:ok, 0} -> :ok
      {:ok, status} -> Mix.raise("host.serve_link: lagrange-serve --link #{row} exited #{status}")
      {:error, message} -> Mix.raise("host.serve_link: #{message}")
    end
  end

  defp row(argv) do
    case OptionParser.parse(argv, strict: [host: :string]) do
      {_, _, [{option, _} | _]} ->
        Mix.raise(
          "host.serve_link: unknown option #{option}; usage: mix host.serve_link ROW [--host NAME]"
        )

      {_, [row], []} ->
        if Regex.match?(@account, row),
          do: row,
          else:
            Mix.raise("host.serve_link: #{row} is no row name; a serving row is named like shop")

      _ ->
        Mix.raise("host.serve_link: usage: mix host.serve_link ROW [--host NAME]")
    end
  end

  defp serving!(%{kind: :loop_host} = config, root, row) do
    case LagrangeHost.Inventory.loop_rows(config, root) do
      {:ok, %{repos: repos}} ->
        served =
          for %{"serve" => serve, "name" => name} <- repos,
              do: {name, LagrangeHost.LoopRows.serve_name(name, serve)}

        case Enum.find(served, fn {name, serve_name} -> row in [name, serve_name] end) do
          {_name, serve_name} ->
            serve_name

          nil ->
            Mix.raise(
              "host.serve_link: row #{row} serves no staging; serving rows: " <>
                if(served == [], do: "none", else: Enum.map_join(served, ", ", &elem(&1, 1)))
            )
        end

      {:error, message} ->
        Mix.raise("host.serve_link: #{message}")
    end
  end

  defp serving!(_config, _root, _row),
    do:
      Mix.raise("host.serve_link: ops/host.exs declares no loop host; a served row lives on one")
end
