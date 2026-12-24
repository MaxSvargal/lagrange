defmodule Mix.Tasks.Host.Converge do
  use Boundary, classify_to: LagrangeHost
  @shortdoc "Converges the product's host with the package's roles and its own"
  @moduledoc """
  Runs the product's playbook under its pinned Ansible, with the product's roles
  ahead of the package's on the roles path. The pinned collections, the product's and those
  the package's roles need, are installed once per `requirements.yml`.

      mix host.converge [--check | --dry-run] [--host NAME] [--tags TAGS] [--follow-main] [--json] [-- ansible-playbook args]

  `--tags access` converges the `access` role alone, sshd included, and the tasks tagged
  `always` (`deployment/FR-477`); its dry run names the roles the tags select.
  `--tags lane_gate` converges a loop host's lane-gate scripts and each repository's
  lane-gate settings and seat clones alone, so a changed `lagrange_loop_lane_gate_*`
  value lands in minutes.
  `--tags health` converges a loop host's health pass and disk keeper alone: their scripts,
  services and timers, and the `mix` shim the pass starts through.

  Each converge prints the Lagrange commit it runs from and warns when it is not the
  `lagrange` pin of `mix.lock` (`deployment/FR-474`). `--host NAME --lagrange REF` converges
  that one host from a clone of the Lagrange checkout at `REF`, under `_build/lagrange/`
  (`deployment/FR-475`).

  Each converge also prints a `PIN-LAG` row: the pin against the `main` of its remote, the
  commits behind and those touching the roles and gate scripts, and never stops on it
  (`deployment/FR-1601`). `--follow-main` moves the pin to that `main` with
  `mix deps.update lagrange` first and converges from it; the commit is the caller's
  (`deployment/FR-1602`).

  Before any host step the source of the pin must hold the pinned commit; one that answers
  and lacks it stops the converge on one `fail pin-source` row (`deployment/FR-9342`). A play
  stopped by a transient host fault (exit 4, a connection reset, a privilege escalation
  timeout) runs again at most twice, each rerun after a `retry` row (`deployment/FR-9343`).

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
    {follow, own} = Enum.split_with(own, &(&1 == "--follow-main"))

    case {follow, lagrange_ref(own, [])} do
      {[_ | _], {_ref, _rest}} ->
        Mix.raise(
          "host.converge: --follow-main moves the pin; --lagrange REF converges another source"
        )

      {[_ | _], nil} ->
        follow_main(own ++ extra, deps)

      {[], {ref, rest}} ->
        from_ref(ref, rest ++ extra, deps)

      {[], nil} ->
        converge(own, extra, deps)
    end
  end

  # The pin moved to its remote's main by `mix deps.update lagrange`, then the converge again
  # from the moved code, without the flag (`deployment/FR-1602`). The commit is the caller's.
  defp follow_main(argv, deps) do
    if System.get_env("LAGRANGE_PATH"),
      do: Mix.raise("host.converge: --follow-main moves the git pin; unset LAGRANGE_PATH")

    root = File.cwd!()

    {url, pin} =
      LagrangeHost.Source.lock_pin(root) ||
        Mix.raise("host.converge: --follow-main: mix.lock pins no git lagrange")

    main =
      case LagrangeHost.Source.main(url) do
        {:ok, main} -> main
        {:error, message} -> Mix.raise("host.converge: --follow-main: #{message}")
      end

    files =
      for name <- ~w(mix.exs mix.lock), path = Path.join(root, name), do: {path, File.read(path)}

    move_ref(Path.join(root, "mix.exs"), pin, main)
    runner = Keyword.get(deps, :runner, &System.cmd/3)

    case runner.("mix", ["deps.update", "lagrange"],
           cd: root,
           into: IO.stream(),
           stderr_to_stdout: true
         ) do
      {_, 0} ->
        :ok

      {_, status} ->
        for {path, {:ok, text}} <- files, do: File.write!(path, text)

        Mix.raise(
          "host.converge: --follow-main: mix deps.update lagrange exited #{status}; mix.exs and mix.lock are restored"
        )
    end

    Mix.shell().info(
      "follow-main: pin #{pin} moved to main #{main} of #{url} by mix deps.update lagrange; " <>
        "commit mix.exs and mix.lock in this repository"
    )

    case runner.("mix", ["host.converge" | argv], cd: root, into: IO.stream()) do
      {_, 0} -> :ok
      {_, status} -> exit({:shutdown, status})
    end
  end

  defp move_ref(path, pin, main) do
    with {:ok, text} <- File.read(path),
         true <- String.contains?(text, pin) do
      File.write!(path, String.replace(text, pin, main))
    end
  end

  defp lagrange_ref([], _seen), do: nil
  defp lagrange_ref(["--lagrange", ref | rest], seen), do: {ref, Enum.reverse(seen, rest)}
  defp lagrange_ref(["--lagrange=" <> ref | rest], seen), do: {ref, Enum.reverse(seen, rest)}
  defp lagrange_ref([arg | rest], seen), do: lagrange_ref(rest, [arg | seen])

  # One host converged from the Lagrange commit `ref` names (`deployment/FR-475`): the same
  # converge again, with `LAGRANGE_PATH` naming a clone at that commit.
  defp from_ref(ref, argv, deps) do
    {opts, _forwarded} = argv |> Enum.take_while(&(&1 != "--")) |> own_options([], [])

    opts[:host] ||
      Mix.raise("host.converge: --lagrange #{ref} converges one host; name it with --host NAME")

    root = File.cwd!()
    checkout = Keyword.get_lazy(deps, :lagrange_checkout, &LagrangeHost.Source.checkout/0)

    dir =
      case LagrangeHost.Source.clone(checkout, ref, Path.join(root, "_build/lagrange")) do
        {:ok, dir} -> dir
        {:error, message} -> Mix.raise("host.converge: #{message}")
      end

    runner = Keyword.get(deps, :runner, &System.cmd/3)

    case runner.("mix", ["host.converge" | argv],
           cd: root,
           env: [{"LAGRANGE_PATH", dir}, {"LAGRANGE_SOURCE_REF", ref}],
           into: IO.stream()
         ) do
      {_, 0} -> :ok
      {_, status} -> exit({:shutdown, status})
    end
  end

  defp ensure_tools(config, root) do
    LagrangeHost.Tools.ensure(config, root)
    LagrangeHost.Tools.ensure_dir(config, root, LagrangeHost.ansible_dir())
  end

  defp converge(own, extra, deps) do
    {opts, forwarded} = own_options(own, [], [])

    root = File.cwd!()
    config = LagrangeHost.instance!(LagrangeHost.load(root), root, opts[:instance])
    inventory = LagrangeHost.Inventory.load(config, root)
    limit = limit(inventory, config, opts[:host])

    dirs = Keyword.get_lazy(deps, :dirs, &LagrangeHost.Playbook.package_dirs/0)

    rows =
      with {:ok, rows} <- LagrangeHost.Inventory.allocation(inventory, dirs),
           {:ok, parts} <- LagrangeHost.Edge.parts(dirs),
           claims =
             LagrangeHost.Inventory.reserved_ports() ++
               LagrangeHost.Edge.contract_ports(rows, parts),
           :ok <- LagrangeHost.Inventory.port_overlap(rows, claims),
           :ok <- LagrangeHost.Playbook.allocation_current(config, root, rows),
           :ok <- LagrangeHost.LoopPins.check(config, root),
           :ok <- LagrangeHost.MapKeys.check(config, root, dirs, limit) do
        rows
      else
        {:error, message} -> Mix.raise("host.converge: #{message}")
      end

    preflight = pin_preflight(root, opts, deps)
    fleet = fleet_args(inventory, config, root, limit)
    Keyword.get(deps, :tools, &ensure_tools/2).(config, root)
    tags = Keyword.get_values(opts, :tags)

    source =
      LagrangeHost.Source.read(
        root,
        Keyword.get_lazy(deps, :lagrange_checkout, &LagrangeHost.Source.checkout/0),
        System.get_env()
      )

    lag = List.wrap(LagrangeHost.Source.lag(root))

    {instance_args, instance_notes} =
      if LagrangeHost.tenant?(inventory, config),
        do: tenant_instance(config),
        else: instance(config, rows)

    args =
      admin_verified(inventory, config, opts[:host]) ++
        instance_args ++
        LagrangeHost.Source.extra_vars(source) ++
        Enum.flat_map(tags, &["--tags", &1]) ++ forwarded ++ Enum.drop(extra, 1) ++ fleet

    check = opts[:check] || opts[:dry_run]

    if opts[:dry_run] do
      {exe, planned, _} = LagrangeHost.converge(config, root, limit: limit, args: args)

      Report.dry_run(
        "host.converge",
        limit || "every host of #{config.inventory}",
        [{exe, planned}],
        opts,
        plays(config, root) ++
          instance_notes ++
          tags_note(config, root, tags) ++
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
    {retries, item} = play(runner, {exe, cmd_args, cmd_opts}, opts, check, 1, [])

    Report.finish(
      "host.converge",
      [LagrangeHost.Source.item(source) | lag] ++
        preflight ++ retries ++ CheckReport.items(report) ++ [item],
      opts
    )

    if config.kind == :loop_host and !check, do: probe_loop(config, root, opts, deps)
  end

  # The play, rerun at most twice when a transient host fault stopped it (`deployment/FR-9343`):
  # ansible's unreachable exit 4, or output naming a connection reset or a privilege
  # escalation timeout. Any other non-zero exit is a task failure and fails at once.
  @runs 3
  @faults [
    {~r/connection reset by peer/i, "connection reset"},
    {~r/timeout \(\d+s\) waiting for privilege escalation prompt/i,
     "privilege escalation timeout"}
  ]

  defp play(runner, {exe, args, cmd_opts} = command, opts, check, run, retries) do
    {out, status} =
      runner.(exe, args, [into: LagrangeHost.Tee.new(Report.stream(opts))] ++ cmd_opts)

    case {status, fault(status, LagrangeHost.Tee.text(out))} do
      {0, _fault} ->
        {Enum.reverse(retries),
         Report.item("ok", "converge", if(check, do: "checked", else: "converged"))}

      {_status, nil} ->
        {Enum.reverse(retries), play_failed("ansible-playbook exited #{status}")}

      {_status, fault} when run < @runs ->
        row =
          Report.item(
            "warn",
            "retry",
            "run #{run} of #{@runs}: ansible-playbook exited #{status}: #{fault}; running the play again"
          )

        play(runner, command, opts, check, run + 1, [row | retries])

      {_status, fault} ->
        {Enum.reverse(retries),
         play_failed("ansible-playbook exited #{status} on #{run} runs: #{fault}")}
    end
  end

  defp play_failed(detail),
    do: Report.item("fail", "converge", detail, "mix host.converge --dry-run")

  defp fault(0, _text), do: nil

  defp fault(status, text) do
    named =
      Enum.find_value(@faults, fn {pattern, name} -> Regex.match?(pattern, text) && name end)

    cond do
      named -> named
      status == 4 -> "a host unreachable"
      true -> nil
    end
  end

  # The pin preflight: before any host step the source of the `lagrange` pin must hold the
  # pinned commit, or the converge stops on one `fail` row and runs no play. A source that
  # does not answer is a `warn` row and never stops the converge.
  defp pin_preflight(root, opts, deps) do
    case LagrangeHost.Source.preflight(root, Keyword.get(deps, :git, &System.cmd/3)) do
      nil -> []
      %{status: "fail"} = item -> Report.finish("host.converge", [item], opts)
      item -> [item]
    end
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

  defp tags_note(_config, _root, []), do: []

  defp tags_note(config, root, tags) do
    wanted = tags |> Enum.flat_map(&String.split(&1, ",", trim: true)) |> MapSet.new()

    selected =
      case YamlElixir.read_from_file(Path.expand(config.playbook, root)) do
        {:ok, plays} -> plays |> roles_tagged() |> Enum.filter(&tagged?(&1, wanted))
        _unreadable -> []
      end

    roles = selected |> Enum.map(&elem(&1, 0)) |> Enum.uniq()
    given = Enum.join(tags, ",")

    case roles do
      [] -> ["--tags #{given} selects no role; only the tasks tagged #{given} or always run"]
      roles -> ["--tags #{given} selects the roles #{Enum.join(roles, ", ")}"]
    end
  end

  defp tagged?({_role, tags}, wanted), do: Enum.any?(tags, &MapSet.member?(wanted, &1))

  defp roles_tagged(%{} = task) do
    own =
      for key <- ~w(ansible.builtin.import_role ansible.builtin.include_role),
          %{"name" => name} = spec <- [task[key]],
          do: {name, List.wrap(task["tags"]) ++ List.wrap(spec["apply"]["tags"])}

    own ++ (task |> Map.values() |> roles_tagged())
  end

  defp roles_tagged(list) when is_list(list), do: Enum.flat_map(list, &roles_tagged/1)
  defp roles_tagged(_value), do: []

  defp proxy_note(nil), do: []
  defp proxy_note(target), do: ["reaches the hosts through the SOCKS5 proxy #{target}"]

  defp own_options([], opts, forwarded), do: {opts, Enum.reverse(forwarded)}

  defp own_options(["--check" | rest], opts, fwd),
    do: own_options(rest, [{:check, true} | opts], fwd)

  defp own_options(["--dry-run" | rest], opts, fwd),
    do: own_options(rest, [{:dry_run, true} | opts], fwd)

  defp own_options(["--json" | rest], opts, fwd),
    do: own_options(rest, [{:json, true} | opts], fwd)

  defp own_options(["--tags", tags | rest], opts, fwd),
    do: own_options(rest, opts ++ [tags: tags], fwd)

  defp own_options(["--tags=" <> tags | rest], opts, fwd),
    do: own_options(rest, opts ++ [tags: tags], fwd)

  defp own_options(["--host", name | rest], opts, fwd),
    do: own_options(rest, [{:host, name} | opts], fwd)

  defp own_options(["--host=" <> name | rest], opts, fwd),
    do: own_options(rest, [{:host, name} | opts], fwd)

  defp own_options(["--instance", name | rest], opts, fwd),
    do: own_options(rest, [{:instance, name} | opts], fwd)

  defp own_options(["--instance=" <> name | rest], opts, fwd),
    do: own_options(rest, [{:instance, name} | opts], fwd)

  defp own_options([arg | rest], opts, fwd), do: own_options(rest, opts, [arg | fwd])

  defp instance(%{instance: nil}, _rows), do: {[], []}

  defp instance(config, rows) do
    row = Enum.find(rows, &(&1["name"] == config.instance)) || %{}
    domain = row |> Map.get("domains", []) |> List.first()
    port = get_in(row, ["slots", "a", "port_base"])

    {[
       "-e",
       "lagrange_product=#{config.instance}",
       "-e",
       "lagrange_release_name=#{config.release}"
     ] ++
       if(domain, do: ["-e", "lagrange_phx_host_default=#{domain}"], else: []),
     ["instance #{config.instance} of release #{config.release} serves on port #{port}"]}
  end

  defp tenant_instance(%{instance: nil}), do: {[], []}

  defp tenant_instance(config) do
    {[
       "-e",
       "lagrange_product=#{config.instance}",
       "-e",
       "lagrange_release_name=#{config.release}",
       "-e",
       "lagrange_instance_release=#{config.release}",
       "-e",
       JSON.encode!(%{"lagrange_products" => [%{"name" => config.instance}]})
     ],
     [
       "instance #{config.instance} of release #{config.release} serves on its row in the host's ledger"
     ]}
  end

  # A loop host's converge logs in by key as its `ansible_user` and becomes root by sudo, which
  # proves the replacement login the `access` role waits for (`deployment/FR-472`).
  defp admin_verified(inventory, %{kind: :loop_host} = config, name) do
    user =
      with {:ok, %{ssh: ssh}} <- LagrangeHost.Inventory.resolve(inventory, config, name),
           [user, _address] <- String.split(ssh, "@", parts: 2) do
        user
      else
        _ -> LagrangeHost.Inventory.get(inventory, "ansible_user")
      end

    if user in [nil, "root"], do: [], else: ["-e", "lagrange_admin_verified=true"]
  end

  defp admin_verified(_inventory, _config, _name), do: []

  # The fleet's values for this host as one variables file (`deployment/FR-479`).
  defp fleet_args(_inventory, %{fleet: nil}, _root, _limit), do: []

  defp fleet_args(inventory, config, root, limit) do
    with {:ok, name} <- fleet_host(inventory, config, limit),
         {:ok, vars} <- LagrangeHost.Fleet.vars(config, root, inventory, name) do
      file =
        Path.join(
          System.tmp_dir!(),
          "lagrange-fleet-#{System.pid()}-#{:rand.uniform(1_000_000_000)}.json"
        )

      File.write!(file, JSON.encode!(vars))
      ["-e", "@" <> file]
    else
      {:error, message} -> Mix.raise("host.converge: #{message}")
    end
  end

  defp fleet_host(_inventory, _config, name) when is_binary(name), do: {:ok, name}

  defp fleet_host(inventory, config, nil) do
    with {:ok, host} <- LagrangeHost.Inventory.resolve(inventory, config, nil),
         do: {:ok, host.name}
  end

  defp limit(_inventory, _config, nil), do: nil

  defp limit(inventory, config, name) do
    case LagrangeHost.Inventory.resolve(inventory, config, name) do
      {:ok, host} -> host.name
      {:error, message} -> Mix.raise("host.converge: #{message}")
    end
  end
end
