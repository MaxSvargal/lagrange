defmodule Mix.Tasks.Host.Converge do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Converges the product's host with the package's roles and its own"
  @moduledoc """
  Runs the product's playbook under its pinned Ansible, with the product's roles
  ahead of the package's on the roles path. The pinned collections, the product's and those
  the package's roles need, are installed once per `requirements.yml`.

      mix host.converge [--check | --dry-run] [--host NAME] [--json] [-- ansible-playbook args]

  `mix host.converge --check -- --tags release_env` asks about the environment, and its
  read-backs of the secrets and the release still run. The tag is not environment-only.
  Without `--check` it also generates a missing secret, writes the file, boots the release,
  sets the platform database roles and stops an epmd that listens off loopback.
  `pg-upgrade.sh` relies on that.

  `--check`, `--dry-run`, `--host` and the proxy: the package README, `mix host.converge`.
  """
  use Mix.Task

  alias LagrangeHost.CheckReport
  alias LagrangeHost.Report

  @impl Mix.Task
  def run(argv), do: run(argv, [])

  @doc false
  def run(argv, deps) do
    {own, extra} = Enum.split_while(argv, &(&1 != "--"))
    {opts, forwarded} = own_options(own, [], [])

    root = File.cwd!()
    config = LagrangeHost.load(root)
    limit = limit(config, root, opts[:host])

    dirs = Keyword.get_lazy(deps, :dirs, &LagrangeHost.Playbook.package_dirs/0)

    with {:ok, rows} <- LagrangeHost.Inventory.allocation(config, root, dirs),
         {:ok, parts} <- LagrangeHost.Edge.parts(dirs),
         claims =
           LagrangeHost.Inventory.reserved_ports() ++
             LagrangeHost.Edge.contract_ports(rows, parts),
         :ok <- LagrangeHost.Inventory.port_overlap(rows, claims),
         :ok <- LagrangeHost.Playbook.allocation_current(config, root, rows),
         :ok <- LagrangeHost.LoopPins.check(config, root) do
      :ok
    else
      {:error, message} -> Mix.raise("host.converge: #{message}")
    end

    fleet = fleet_args(config, root, limit)
    LagrangeHost.Tools.ensure(config, root)
    LagrangeHost.Tools.ensure_dir(config, root, LagrangeHost.ansible_dir())
    args = forwarded ++ Enum.drop(extra, 1) ++ fleet
    check = opts[:check] || opts[:dry_run]

    if opts[:dry_run] do
      {exe, planned, _} = LagrangeHost.converge(config, root, limit: limit, args: args)

      Report.dry_run(
        "host.converge",
        limit || "every host of #{config.inventory}",
        [{exe, planned}],
        opts,
        plays(config, root) ++
          ["runs under --check --diff, which skips command and shell tasks"] ++
          proxy_note(LagrangeHost.Proxy.target())
      )
    end

    report = if check, do: CheckReport.path()

    {exe, cmd_args, cmd_opts} =
      LagrangeHost.converge(config, root,
        check: check,
        limit: limit,
        args: args,
        check_report: report
      )

    runner = Keyword.get(deps, :runner, &System.cmd/3)

    item =
      case runner.(exe, cmd_args, [into: Report.stream(opts)] ++ cmd_opts) do
        {_, 0} ->
          Report.item("ok", "converge", if(check, do: "checked", else: "converged"))

        {_, status} ->
          Report.item(
            "fail",
            "converge",
            "ansible-playbook exited #{status}",
            "mix host.converge --dry-run"
          )
      end

    Report.finish("host.converge", CheckReport.items(report) ++ [item], opts)
    if config.kind == :loop_host and !check, do: probe_loop(config, root, opts, deps)
  end

  # A converged loop host ends with the probe of `mix host.probe --loop` in warning mode
  # (`deployment/FR-251`, design D8): its rows print after the converge's own, and none of them,
  # a signed-out agent CLI included, fails the converge.
  defp probe_loop(config, root, opts, deps) do
    rows =
      try do
        LagrangeHost.LoopProbe.items(
          config,
          root,
          [host: opts[:host]],
          Keyword.take(deps, [:remote_runner])
          |> Enum.map(fn {_, runner} -> {:runner, runner} end)
        )
      rescue
        error in Mix.Error ->
          [Report.item("warn", "probe", "the loop probe did not run: #{error.message}")]
      end

    Report.print(rows, opts)
  end

  defp plays(config, root) do
    case YamlElixir.read_from_file(Path.expand(config.playbook, root)) do
      {:ok, plays} when is_list(plays) ->
        for %{} = play <- plays, do: "play: #{play["name"] || "on #{play["hosts"]}"}"

      _unreadable ->
        []
    end
  end

  defp proxy_note(nil), do: []
  defp proxy_note(target), do: ["reaches the hosts through the SOCKS5 proxy #{target}"]

  defp own_options([], opts, forwarded), do: {opts, Enum.reverse(forwarded)}

  defp own_options(["--check" | rest], opts, fwd),
    do: own_options(rest, [{:check, true} | opts], fwd)

  defp own_options(["--dry-run" | rest], opts, fwd),
    do: own_options(rest, [{:dry_run, true} | opts], fwd)

  defp own_options(["--json" | rest], opts, fwd),
    do: own_options(rest, [{:json, true} | opts], fwd)

  defp own_options(["--host", name | rest], opts, fwd),
    do: own_options(rest, [{:host, name} | opts], fwd)

  defp own_options(["--host=" <> name | rest], opts, fwd),
    do: own_options(rest, [{:host, name} | opts], fwd)

  defp own_options([arg | rest], opts, fwd), do: own_options(rest, opts, [arg | fwd])

  # The fleet's values for this host as one variables file (`deployment/FR-479`).
  defp fleet_args(%{fleet: nil}, _root, _limit), do: []

  defp fleet_args(config, root, limit) do
    with {:ok, name} <- fleet_host(config, root, limit),
         {:ok, vars} <- LagrangeHost.Fleet.vars(config, root, name) do
      file =
        Path.join(System.tmp_dir!(), "lagrange-fleet-#{System.unique_integer([:positive])}.json")

      File.write!(file, JSON.encode!(vars))
      ["-e", "@" <> file]
    else
      {:error, message} -> Mix.raise("host.converge: #{message}")
    end
  end

  defp fleet_host(_config, _root, name) when is_binary(name), do: {:ok, name}

  defp fleet_host(config, root, nil) do
    with {:ok, host} <- LagrangeHost.Inventory.resolve(config, root, nil), do: {:ok, host.name}
  end

  defp limit(_config, _root, nil), do: nil

  defp limit(config, root, name) do
    case LagrangeHost.Inventory.resolve(config, root, name) do
      {:ok, host} -> host.name
      {:error, message} -> Mix.raise("host.converge: #{message}")
    end
  end
end
