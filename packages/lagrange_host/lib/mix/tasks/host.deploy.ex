defmodule Mix.Tasks.Host.Deploy do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Deploys HEAD to the platform host and reads its status"
  @moduledoc """
  Sends this checkout's commit to the host and runs the product's `ops/host/deploy.sh`
  there, or Lagrange's when the product ships none (`deployment/FR-098/S3`), keeps the full output in `~/.local/state/lagrange/deploys/`, then runs `host.status`.
  Lagrange's converges the roles tagged `runtime`, or the `push_tags` of `ops/host.exs`, on
  that host before the push (`deployment/FR-267`), and a failed converge stops the deploy. When
  the ssh user has no root there it names the converge the host admin runs and deploys on: the
  build runs as the build account and the cutover as the cutover account, from the scripts
  converge installs in `/usr/local/lib/lagrange/<release>/bin` (`deployment/FR-1499`, `FR-1500`).
  It appends a `deploy_run` event at its start and one at its end with the outcome `ok` or
  `failed`, whatever the outcome (`observability/FR-041`).

      mix host.deploy [--host NAME] [--no-start] [--allow-unmerged] [--replaces SHA] [--dry-run] [--json]

  Before the push it merges the commit the host serves into HEAD when HEAD lacks it
  (`deployment/FR-1942`), after the cutover it pushes the deployed commit to
  `refs/deployed/<host>` on the deploy remote (`deployment/FR-1943`), and it ends naming the
  live commits that remote's default branch lacks (`deployment/FR-1944`).

  The checks after the cutover, the branch check, the lock, the flags and the exit codes: the
  package README, `mix host.deploy`.
  """
  use Mix.Task

  alias LagrangeHost.Report

  @lessons Gatehouse.Lessons
  @events Gatehouse.Events
  @after_cutover "the cutover succeeded and a later check failed"
  @do_not_redeploy "deploy at most once more before mix host.rollback: the release before " <>
                     "this deploy stays a rollback target, as previous-2, through one more " <>
                     "deploy and no further"

  @impl Mix.Task
  def run(argv), do: run(argv, [])

  @doc false
  def run(argv, deps) do
    Application.ensure_all_started(:req)

    {opts, _, _} =
      OptionParser.parse(argv,
        strict:
          [
            host: :string,
            instance: :string,
            no_start: :boolean,
            allow_unmerged: :boolean,
            replaces: :string
          ] ++
            Report.switches()
      )

    root = File.cwd!()
    config = LagrangeHost.instance!(LagrangeHost.load(root), root, opts[:instance])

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

    trunk = LagrangeHost.trunk_host(config, host.name)
    sha = head(root)
    sha = if opts[:dry_run], do: sha, else: live!(config, root, opts, deps, trunk, sha)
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
        opts,
        instance_notes(config, trunk)
      )
    else
      recorded(root, host.name, sha, fn ->
        deploy(
          config,
          root,
          opts,
          Keyword.merge(deps, accepted: accepted, host: trunk),
          sha,
          {script, args, env}
        )
      end)
    end
  end

  # `observability/FR-041`: a `deploy_run` event at the start and one at the end,
  # `ok` when the deploy returns and `failed` when it raises or exits.
  defp recorded(root, target, sha, fun) do
    deploy_run(root, %{"phase" => "start", "target" => target, "sha" => sha})

    try do
      result = fun.()
      deploy_run(root, %{"phase" => "end", "target" => target, "sha" => sha, "outcome" => "ok"})
      result
    catch
      kind, reason ->
        deploy_run(root, %{
          "phase" => "end",
          "target" => target,
          "sha" => sha,
          "outcome" => "failed"
        })

        :erlang.raise(kind, reason, __STACKTRACE__)
    end
  end

  defp deploy_run(root, data) do
    if Code.ensure_loaded?(@events),
      do: apply(@events, :append, [root, "deploy_run", data, [source: "host.deploy"]])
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
        items =
          digest(log) ++
            Report.read(config, root, opts[:host], deps) ++ live(config, root, deps[:host], sha)

        with %{} = item <- failing(items), do: lesson.("deploy: failed #{unit(item)}")
        Report.finish("host.deploy", items, opts)

      {0, _} ->
        from = DateTime.utc_now()
        status = Report.read(config, root, opts[:host], deps)
        logs = settled(config, root, opts, deps, from)
        {health, published} = health(config, root, opts, deps)
        health = health ++ published(config, published, deps)
        items = digest(log) ++ logs ++ health ++ status ++ live(config, root, deps[:host], sha)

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

        items =
          LagrangeHost.Health.items(output, fn list ->
            {exe, args} =
              LagrangeHost.Remote.ssh(host.ssh, LagrangeHost.Health.command(config, list))

            Enum.join([exe | args], " ")
          end)

        {items, LagrangeHost.Health.published(output)}

      {:error, message} ->
        Mix.raise("host.deploy: #{message}")
    end
  end

  defp published(config, hostnames, deps) do
    opts =
      [sample: config.published_sample] ++ Keyword.take(deps, [:request, :sleep, :now, :wait])

    LagrangeHost.Published.report(hostnames, "mix host.sites", opts)
  rescue
    error -> [published_failed(Exception.message(error))]
  catch
    :exit, reason -> [published_failed(Exception.format_exit(reason))]
  end

  defp published_failed(reason),
    do:
      Report.item(
        "fail",
        "published",
        "requesting the published hosts failed: #{reason}",
        "mix host.sites"
      )

  defp head(root) do
    {sha, 0} = System.cmd("git", ["rev-parse", "HEAD"], cd: root)
    String.trim(sha)
  end

  defp live!(config, root, opts, deps, host, head) do
    remote = config.deploy_remote
    serving = Report.serving(Report.read(config, root, opts[:host], deps))
    plan = LagrangeHost.Trunk.serving!(root, remote, host, serving, opts[:replaces])
    unless opts[:allow_unmerged], do: LagrangeHost.Trunk.merged!(root, remote, head, serving)

    case plan do
      {:merge, serving} ->
        commits = LagrangeHost.Trunk.merge!(root, serving)

        say(
          opts,
          "host.deploy: merged the serving commit #{serving} into HEAD: " <>
            Enum.join(commits, "; ")
        )

        head(root)

      _kept ->
        head
    end
  end

  defp live(config, root, host, sha) do
    Enum.reject(
      [
        LagrangeHost.Trunk.publish(root, config.deploy_remote, host, sha),
        LagrangeHost.Trunk.lacking(root, config.deploy_remote, host, sha)
      ],
      &is_nil/1
    )
  end

  defp instance_notes(%{instance: nil}, _trunk), do: []

  defp instance_notes(config, trunk),
    do: [
      "instance #{config.instance} of release #{config.release}",
      "the live commit goes to #{LagrangeHost.Trunk.ref(trunk)}"
    ]

  defp say(opts, line),
    do: if(opts[:json], do: IO.puts(:stderr, line), else: Mix.shell().info(line))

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

  # ⚠️ The content digest the build printed as `digest: VALUE` in the deploy's own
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
