defmodule Mix.Tasks.Host.Deploy do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Deploys HEAD to the platform host and reads its status"
  @moduledoc """
  Sends this checkout's commit to the host and runs the product's `ops/host/deploy.sh`
  there, or Lagrange's when the product ships none (`deployment/FR-098/S3`), keeps the full output in `~/.local/state/lagrange/deploys/`, then runs `host.status`.

      mix host.deploy [--host NAME] [--no-start] [--dry-run] [--json]

  The host half holds the deploy lock, so a second deploy is refused while one runs.
  The new slot's setup runs the product's boot checks first (`platform/FR-073`), so a
  failing check stops the deploy before the switch and its lines print here.

  `--dry-run` prints the push, the remote deploy and the status command, and runs none.
  `--json` prints the status items as JSON lines; a failing one names its next command.

  The exit says which half failed (`deployment/FR-200`). `fail cutover` exits 1. A good
  cutover prints `ok cutover`, and a status item failing after it exits 3 and warns not to
  deploy again, because a second deploy moves `previous` off the release a rollback needs.
  `--no-start` starts nothing, so it has no cutover item and exits 1 on a failing item.
  """
  use Mix.Task

  alias LagrangeHost.Report

  @after_cutover "the cutover succeeded and a later check failed"
  @do_not_redeploy "do not run mix host.deploy again: a second deploy moves previous off the " <>
                     "release a rollback needs"

  @impl Mix.Task
  def run(argv), do: run(argv, [])

  @doc false
  def run(argv, deps) do
    {opts, _, _} =
      OptionParser.parse(argv, strict: [host: :string, no_start: :boolean] ++ Report.switches())

    root = File.cwd!()
    config = LagrangeHost.load(root)

    host =
      case LagrangeHost.Inventory.resolve(config, root, opts[:host]) do
        {:ok, host} -> host
        {:error, message} -> Mix.raise("host.deploy: #{message}")
      end

    {sha, 0} = System.cmd("git", ["rev-parse", "HEAD"], cd: root)
    sha = String.trim(sha)
    no_start = if opts[:no_start], do: ["--no-start"], else: []
    {script, env} = LagrangeHost.deploy_script(config, root)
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
      deploy(config, root, opts, deps, sha, {script, args, env})
    end
  end

  defp deploy(config, root, opts, deps, sha, {script, args, env}) do
    log =
      if deps[:state],
        do: LagrangeHost.Deploy.log_path(sha, DateTime.utc_now(), deps[:state]),
        else: LagrangeHost.Deploy.log_path(sha)

    unless opts[:json], do: Mix.shell().info("host.deploy: output kept in #{log}")
    device = if opts[:json], do: :stderr, else: :stdio

    case {LagrangeHost.Deploy.tee(script, args, log, cd: root, env: env, device: device),
          opts[:no_start]} do
      {0, true} ->
        Report.finish("host.deploy", Report.status(config, root, opts[:host], deps), opts)

      {0, _} ->
        after_cutover(sha, Report.status(config, root, opts[:host], deps), opts)

      {status, true} ->
        failed("deploy", "deploy.sh exited #{status}; output in #{log}", opts)

      {status, _} ->
        failed("cutover", "the cutover failed: deploy.sh exited #{status}; output in #{log}", opts)
    end
  end

  defp failed(item, detail, opts) do
    Report.finish("host.deploy", [Report.item("fail", item, detail, "mix host.status")], opts)
  end

  defp after_cutover(sha, items, opts) do
    cutover = Report.item("ok", "cutover", "#{sha} is cut over")

    if Enum.any?(items, &(&1.status == "fail")) do
      Report.finish(
        "host.deploy",
        [cutover | Enum.map(items, &not_a_redeploy/1)] ++
          [Report.item("warn", "redeploy", @do_not_redeploy)],
        opts,
        headline: "#{@after_cutover}, so do not run mix host.deploy again",
        exit_status: 3
      )
    else
      Report.finish("host.deploy", [cutover | items], opts)
    end
  end

  defp not_a_redeploy(%{next: "mix host.deploy"} = item), do: %{item | next: "mix host.status"}
  defp not_a_redeploy(item), do: item
end
