defmodule Mix.Tasks.Host.Sites do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Requests the host's published sites and reports each one's HTTP status"
  @moduledoc """
  Asks the serving release for the hostnames whose environment's latest deployment went
  live, requests them over HTTPS a batch at a time, waiting through the starting page, and
  prints one `published:HOST` item each (`deployment/FR-314`). A request to a stopped
  sandbox's hostname starts it; `--wake` also asks the release to start each failed one of
  a batch before requesting it.

      mix host.sites [--host NAME] [--sample N] [--batch 3] [--wait 120] [--wake] [--json]

  `--sample` requests that many at random; `--wait` is the seconds a hostname may stay
  starting or answer 5xx. A 5xx other than the starting or not-published page exits 1.
  `--dry-run` prints the listing command and runs nothing.
  """
  use Mix.Task

  alias LagrangeHost.Published
  alias LagrangeHost.Report

  @hostname ~r/\A[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+\z/

  @impl Mix.Task
  def run(argv), do: run(argv, [])

  @doc false
  def run(argv, deps) do
    {opts, _, _} =
      OptionParser.parse(argv,
        strict:
          [host: :string, sample: :integer, batch: :integer, wait: :integer, wake: :boolean] ++
            Report.switches()
      )

    root = File.cwd!()
    config = LagrangeHost.load(root)
    list = LagrangeHost.Health.command(config, "published")

    if opts[:dry_run] do
      {:ok, host} = resolve(config, root, opts[:host])
      Report.dry_run("host.sites", host.ssh, [LagrangeHost.Remote.ssh(host.ssh, list)], opts)
    else
      hostnames = hostnames(config, root, opts, deps, list)

      probe =
        Keyword.take(opts, [:batch, :wait]) ++
          Keyword.take(deps, [:request, :sleep, :wait]) ++
          if(opts[:wake], do: [before_batch: &wake(config, root, opts, deps, &1)], else: [])

      items =
        case hostnames |> Published.sample(opts[:sample] || :all) |> Published.probe(probe) do
          [] -> [Report.item("ok", "published", "no hostname is published")]
          answers -> Published.items(answers, "mix host.sites --wake")
        end

      Report.finish("host.sites", items, opts)
    end
  end

  defp hostnames(config, root, opts, deps, list) do
    case LagrangeHost.Remote.read(config, root, opts[:host], list, Keyword.put(deps, :into, "")) do
      {:ok, output, 0} ->
        output |> String.split("\n", trim: true) |> Enum.filter(&(&1 =~ @hostname))

      {:ok, output, status} ->
        Mix.raise("host.sites: listing exited #{status}: #{String.trim(output)}")

      {:error, message} ->
        Mix.raise("host.sites: #{message}")
    end
  end

  defp wake(config, root, opts, deps, hosts) do
    command = LagrangeHost.host_command(config, :eval) ++ [wake_expression(hosts)]
    remote = Keyword.put(deps, :into, Report.stream(opts))
    LagrangeHost.Remote.run(config, root, opts[:host], command, remote)
  end

  @doc false
  @spec wake_expression([String.t()]) :: String.t()
  def wake_expression(hosts),
    do:
      "Enum.each(Lagrange.Hosting.PublishedHosts.wake(#{inspect(hosts)}), " <>
        "&IO.puts(\"\#{&1}: start requested\"))"

  defp resolve(config, root, host) do
    with {:error, message} <- LagrangeHost.Inventory.resolve(config, root, host),
         do: Mix.raise("host.sites: #{message}")
  end
end
