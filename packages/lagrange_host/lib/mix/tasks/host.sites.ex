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

  `--sample` requests that many at random; `--batch` (1 to 4) how many at once; `--wait` the
  seconds a hostname may stay starting, answer another 5xx or not answer. An answer other
  than 2xx, the starting page or the not-published page exits 1, as does a wake that fails.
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
    Application.ensure_all_started(:req)

    {opts, _, _} =
      OptionParser.parse(argv,
        strict:
          [host: :string, sample: :integer, batch: :integer, wait: :integer, wake: :boolean] ++
            Report.switches()
      )

    with batch when not is_nil(batch) and batch not in 1..4 <- opts[:batch],
         do: Mix.raise("host.sites: --batch is #{batch}; pass 1 to 4")

    root = File.cwd!()
    config = LagrangeHost.load(root)
    list = LagrangeHost.Health.command(config, "published")

    if opts[:dry_run] do
      {:ok, host} = resolve(config, root, opts[:host])
      Report.dry_run("host.sites", host.ssh, [LagrangeHost.Remote.ssh(host.ssh, list)], opts)
    else
      {hostnames, dropped} = hostnames(config, root, opts, deps, list)
      {:ok, failed_wakes} = Agent.start_link(fn -> [] end)

      wake = fn hosts ->
        failed = wake(config, root, opts, deps, hosts)
        Agent.update(failed_wakes, &(&1 ++ failed))
      end

      probe =
        [sample: opts[:sample] || :all, each: true] ++
          Keyword.take(opts, [:batch, :wait]) ++
          Keyword.take(deps, [:request, :sleep, :now, :wait]) ++
          if(opts[:wake], do: [before_batch: wake], else: [])

      items = Published.report(hostnames, "mix host.sites --wake", probe)
      wakes = Agent.get(failed_wakes, & &1)
      Agent.stop(failed_wakes)

      Report.finish("host.sites", dropped ++ wakes ++ items, opts)
    end
  end

  defp hostnames(config, root, opts, deps, list) do
    case LagrangeHost.Remote.read(config, root, opts[:host], list, Keyword.put(deps, :into, "")) do
      {:ok, output, 0} ->
        {hostnames, dropped} =
          output |> String.split("\n", trim: true) |> Enum.split_with(&(&1 =~ @hostname))

        {hostnames,
         for(line <- dropped, do: Report.item("warn", "listing", "not a hostname: #{line}"))}

      {:ok, output, status} ->
        Mix.raise("host.sites: listing exited #{status}: #{String.trim(output)}")

      {:error, message} ->
        Mix.raise("host.sites: #{message}")
    end
  end

  defp wake(config, root, opts, deps, hosts) do
    command = LagrangeHost.host_command(config, :eval)

    remote =
      deps
      |> Keyword.put(:into, Report.stream(opts))
      |> Keyword.put(:stdin, wake_expression(hosts))

    batch = Enum.join(hosts, ", ")

    case LagrangeHost.Remote.run(config, root, opts[:host], command, remote) do
      {:ok, 0} ->
        []

      {:ok, status} ->
        [Report.item("fail", "wake", "waking #{batch} exited #{status}", "mix host.status")]

      {:error, message} ->
        [Report.item("fail", "wake", "waking #{batch}: #{message}", "mix host.status")]
    end
  end

  defp wake_expression(hosts),
    do:
      "Enum.each(Lagrange.Hosting.PublishedHosts.wake(#{inspect(hosts)}), " <>
        "&IO.puts(\"\#{&1}: start requested\"))"

  defp resolve(config, root, host) do
    with {:error, message} <- LagrangeHost.Inventory.resolve(config, root, host),
         do: Mix.raise("host.sites: #{message}")
  end
end
