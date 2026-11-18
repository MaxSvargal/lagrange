defmodule Mix.Tasks.Host.Deploy do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Deploys HEAD to the platform host and reads its status"
  @moduledoc """
  Sends this checkout's commit to the host and runs the product's `ops/host/deploy.sh`
  there, or Lagrange's when the product ships none (`deployment/FR-098/S3`), keeps the full output in `~/.local/state/lagrange/deploys/`, then runs `host.status`.
  Lagrange's converges the roles tagged `runtime`, or the `push_tags` of `ops/host.exs`, on
  that host before the push (`deployment/FR-267`), and a failed converge stops the deploy.
  After the cutover it reads the journal of the product's units and those the registered
  roles manifests declare for
  the `settle` seconds of `ops/host.exs` (`deployment/FR-221`), and each warning or error
  line no row of `ops/host_accepted_logs.tsv` accepts fails the deploy. A row of that table
  with no reason refuses the deploy before the push.
  At the end of that window it asks the serving release for the sandbox records failed by
  a host cause, those starting past the start's hold and the firing operator alerts
  (`deployment/FR-223`, `LagrangeHost.Health`); any of them fails the deploy.
  A deploy that fails, degrades or meets a health finding appends one `host` row to the
  lessons journal when Gatehouse is loaded and the product commits `openspec/lessons.tsv`
  (`verification/FR-1014`).

      mix host.deploy [--host NAME] [--no-start] [--dry-run] [--json]

  The host half holds the deploy lock, so a second deploy is refused while one runs.
  The new slot's setup runs the product's boot checks first (`platform/FR-073`), so a
  failing check stops the deploy before the switch and its lines print here.

  `--dry-run` prints the push, the remote deploy and the status command, and runs none.
  `--json` prints the status items as JSON lines; a failing one names its next command.
  The `digest` item names the content digest the build printed, the one
  `release.sh activate` checks and a staging tag records.

  A failed cutover exits 1. A good cutover whose later check fails exits 3 and warns that
  one more deploy is the last before a rollback: the host keeps two rollback targets,
  `previous` and `previous-2`, so the release before this deploy stays reachable through
  one more deploy and no further (`deployment/FR-200`, `deployment/FR-428`). `--no-start`
  has no cutover and exits 1.
  """
  use Mix.Task

  alias LagrangeHost.Report

  @lessons Gatehouse.Lessons
  @after_cutover "the cutover succeeded and a later check failed"
  @do_not_redeploy "deploy at most once more before mix host.rollback: the release before " <>
                     "this deploy stays a rollback target, as previous-2, through one more " <>
                     "deploy and no further"

  @impl Mix.Task
  def run(argv), do: run(argv, [])

  @doc false
  def run(argv, deps) do
    {opts, _, _} =
      OptionParser.parse(argv, strict: [host: :string, no_start: :boolean] ++ Report.switches())

    root = File.cwd!()
    config = LagrangeHost.load(root)

    accepted =
      case LagrangeHost.Logs.accepted(root) do
        {:ok, rows} -> rows
        {:error, message} -> Mix.raise("host.deploy: #{message}")
      end

    host =
      case LagrangeHost.Inventory.resolve(config, root, opts[:host]) do
        {:ok, host} -> host
        {:error, message} -> Mix.raise("host.deploy: #{message}")
      end

    {sha, 0} = System.cmd("git", ["rev-parse", "HEAD"], cd: root)
    sha = String.trim(sha)
    no_start = if opts[:no_start], do: ["--no-start"], else: []
    {script, env} = LagrangeHost.workstation_script(config, root, "deploy.sh")

    tags = if config.push_tags == [], do: ["runtime"], else: config.push_tags

    env =
      env ++
        [{"LAGRANGE_PUSH_TAGS", Enum.join(tags, ",")}, {"LAGRANGE_HOST", host.name}] ++
        LagrangeHost.steps_env(config, root)

    args = ["--push", host.ssh] ++ no_start

    if opts[:dry_run] do
      Report.dry_run(
        "host.deploy",
        host.ssh,
        [
          {"env", Enum.map(env, fn {k, v} -> "#{k}=#{v}" end) ++ [script | args]},
          LagrangeHost.Remote.ssh(
            host.ssh,
            LagrangeHost.host_command(config, :deploy, root) ++ [sha | no_start]
          ),
          LagrangeHost.Remote.ssh(host.ssh, LagrangeHost.host_command(config, :status))
        ],
        opts
      )
    else
      deploy(config, root, opts, Keyword.put(deps, :accepted, accepted), sha, {script, args, env})
    end
  end

  defp deploy(config, root, opts, deps, sha, {script, args, env}) do
    lesson = lesson(root, deps, System.monotonic_time(:second))

    log =
      if deps[:state],
        do: LagrangeHost.Deploy.log_path(sha, DateTime.utc_now(), deps[:state]),
        else: LagrangeHost.Deploy.log_path(sha)

    unless opts[:json], do: Mix.shell().info("host.deploy: output kept in #{log}")
    device = if opts[:json], do: :stderr, else: :stdio

    case {LagrangeHost.Deploy.tee(script, args, log, cd: root, env: env, device: device),
          opts[:no_start]} do
      {0, true} ->
        items = digest(log) ++ Report.status(config, root, opts[:host], deps)
        with %{} = item <- failing(items), do: lesson.("deploy: failed #{unit(item)}")
        Report.finish("host.deploy", items, opts)

      {0, _} ->
        from = DateTime.utc_now()
        status = Report.status(config, root, opts[:host], deps)
        logs = settled(config, root, opts, deps, from)
        health = health(config, root, opts, deps)
        items = digest(log) ++ logs ++ health ++ status

        case {failing(health), failing(items)} do
          {%{} = item, _} -> lesson.("deploy-health: #{item.item}")
          {nil, %{} = item} -> lesson.("deploy: degraded #{unit(item)}")
          {nil, nil} -> :ok
        end

        after_cutover(sha, items, opts)

      {status, true} ->
        lesson.("deploy: failed deploy")
        failed(log, "deploy", "deploy.sh exited #{status}; output in #{log}", opts)

      {status, _} ->
        lesson.("deploy: failed cutover")

        failed(
          log,
          "cutover",
          "the cutover failed: deploy.sh exited #{status}; output in #{log}",
          opts
        )
    end
  end

  defp settled(config, root, opts, deps, from) do
    to = DateTime.add(from, config.settle, :second)
    wait = DateTime.diff(to, DateTime.utc_now(), :millisecond)
    if wait > 0, do: Process.sleep(wait)

    argv = LagrangeHost.Logs.window(LagrangeHost.Logs.units(config, root), from, to)

    case LagrangeHost.Remote.read(config, root, opts[:host], argv, Keyword.put(deps, :into, "")) do
      {:ok, output, 0} ->
        window = "#{LagrangeHost.Logs.stamp(from)} to #{LagrangeHost.Logs.stamp(to)}"
        logs(output, deps[:accepted], window, LagrangeHost.Logs.stamp(from))

      {:ok, _output, status} ->
        [Report.item("fail", "logs", "journalctl exited #{status}", "mix host.logs")]

      {:error, message} ->
        Mix.raise("host.deploy: #{message}")
    end
  end

  defp health(config, root, opts, deps) do
    argv = LagrangeHost.Health.command(config)

    case LagrangeHost.Remote.read(config, root, opts[:host], argv, Keyword.put(deps, :into, "")) do
      {:ok, output, _status} ->
        {:ok, host} = LagrangeHost.Inventory.resolve(config, root, opts[:host])

        LagrangeHost.Health.items(output, fn list ->
          {exe, args} =
            LagrangeHost.Remote.ssh(host.ssh, LagrangeHost.Health.command(config, list))

          Enum.join([exe | args], " ")
        end)

      {:error, message} ->
        Mix.raise("host.deploy: #{message}")
    end
  end

  defp logs(output, accepted, window, since) do
    case LagrangeHost.Logs.unaccepted(LagrangeHost.Logs.flagged(output), accepted) do
      {[], count} ->
        [Report.item("ok", "logs", "no warning or error from #{window}, #{count} accepted")]

      {lines, _count} ->
        for line <- lines do
          Report.item(
            "fail",
            "log",
            "#{line.unit}: #{line.message}",
            "mix host.logs #{line.unit} --since '#{since}'"
          )
        end
    end
  end

  defp failed(log, item, detail, opts) do
    Report.finish(
      "host.deploy",
      digest(log) ++ [Report.item("fail", item, detail, "mix host.status")],
      opts
    )
  end

  # The content digest the build printed as `digest: VALUE` in the deploy's own
  # output; never `host.status`, which names the release serving, the previous
  # one after a failed cutover.
  defp digest(log) do
    with {:ok, output} <- File.read(log),
         [_ | _] = found <- Regex.scan(~r/^digest: (\S+)$/m, output) do
      [Report.item("ok", "digest", found |> List.last() |> List.last())]
    else
      _none -> []
    end
  end

  defp after_cutover(sha, items, opts) do
    cutover = Report.item("ok", "cutover", "#{sha} is cut over")

    if Enum.any?(items, &(&1.status == "fail")) do
      Report.finish(
        "host.deploy",
        [cutover | Enum.map(items, &not_a_redeploy/1)] ++
          [Report.item("warn", "redeploy", @do_not_redeploy)],
        opts,
        headline: "#{@after_cutover}, so deploy at most once more before mix host.rollback",
        exit_status: 3
      )
    else
      Report.finish("host.deploy", [cutover | items], opts)
    end
  end

  defp not_a_redeploy(%{next: "mix host.deploy"} = item), do: %{item | next: "mix host.status"}
  defp not_a_redeploy(item), do: item

  defp failing(items), do: Enum.find(items, &(&1.status == "fail"))

  defp unit(%{item: "log", detail: detail}), do: detail |> String.split(":", parts: 2) |> hd()
  defp unit(%{item: item}), do: item

  defp lesson(root, deps, started) do
    fn signature ->
      if Code.ensure_loaded?(@lessons) do
        minutes = ceil((System.monotonic_time(:second) - started) / 60)
        apply(@lessons, :note, [root, signature, "host", minutes, deps[:lessons] || []])
      end
    end
  end
end
