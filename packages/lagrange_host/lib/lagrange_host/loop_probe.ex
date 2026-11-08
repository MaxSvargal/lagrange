defmodule LagrangeHost.LoopProbe do
  @moduledoc """
  `mix host.probe --loop` (`deployment/FR-251`): what a loop run would miss on each account,
  read over SSH as that account and changing nothing.

  One script, `priv/bin/probe-loop.sh`, is sent through `LagrangeHost.Remote` with
  `sudo -n /usr/local/bin/lagrange-as ACCOUNT sh -c SCRIPT` for each account, which sets the account's `HOME` and the pinned toolchain without a login shell to re-expand the arguments. It prints `ok|warn|fail ACCOUNT:ITEM DETAIL` rows,
  which this module turns into `LagrangeHost.Report` items. What the script compares with
  comes from the declaration: the `[tools]` pins of the repository's `mise.toml`, the floor of
  `fs.inotify.max_user_watches` the `confinement` role sets (the inventory's
  `lagrange_sysctls` over the role's default), the mirrors, and the account's repositories.
  """
  @moduledoc tier: :internal

  alias LagrangeHost.Inventory
  alias LagrangeHost.LoopPins
  alias LagrangeHost.Remote
  alias LagrangeHost.Report

  @script Path.join(LagrangeHost.priv(), "bin/probe-loop.sh")
  @role_defaults Path.join(LagrangeHost.priv(), "ansible/roles/confinement/defaults/main.yml")
  @watches "fs.inotify.max_user_watches"
  @skill "lagrange-lane-protocol"

  # The executable and the version command a pinned tool is read with, and how much of the
  # pin the command reports. A tool not listed is read as `<last segment> --version`.
  @erl ~S|erl -noshell -eval 'io:format("~s~n", [erlang:system_info(otp_release)]), halt().'|
  @tools %{
    "erlang" => {"erl", @erl, :major},
    "elixir" => {"elixir", "elixir --version", :before_otp}
  }

  @doc """
  The items for the accounts of the loop host, one `ACCOUNT:ITEM` row each. `opts` take
  `:host` and `:account`; `deps` go to `LagrangeHost.Remote.read/5`.
  """
  @spec items(LagrangeHost.config(), Path.t(), keyword(), keyword()) :: [Report.item()]
  def items(config, root, opts, deps) do
    host = host!(config, root, opts[:host])

    with {:ok, rows} <- Inventory.loop_rows(config, root),
         {:ok, pins} <- LoopPins.read(root) do
      accounts = accounts(rows.accounts, opts[:account])
      specs = specs(config, root, rows, pins)

      Enum.flat_map(accounts, fn account ->
        probe(config, root, opts[:host], host, account, specs, deps)
      end)
    else
      {:error, message} -> Mix.raise("host.probe: #{message}")
    end
  end

  defp host!(config, root, name) do
    case Inventory.resolve(config, root, name) do
      {:ok, host} -> host
      {:error, message} -> Mix.raise("host.probe: #{message}")
    end
  end

  defp accounts(rows, nil), do: rows

  defp accounts(rows, name) do
    case Enum.filter(rows, &(&1["name"] == name)) do
      [] -> Mix.raise("host.probe: no account #{name} in lagrange_loop_accounts")
      found -> found
    end
  end

  # The fixed part of the script's arguments: floor and database port, then one spec per check.
  defp specs(config, root, rows, pins) do
    sysctls = Inventory.loop_var(config, root, "lagrange_sysctls") || role_sysctls()
    floor = sysctls[@watches] || role_sysctls()[@watches]
    port = Inventory.loop_var(config, root, "lagrange_loop_db_port") || 5432
    mirrors = Inventory.loop_var(config, root, "lagrange_loop_mirror_root") || "/srv/git"

    %{
      floor: to_string(floor),
      port: to_string(port),
      mirrors: mirrors,
      repos: Map.new(rows.repos, &{&1["name"], &1}),
      pins: Enum.map(pins, &tool_spec/1)
    }
  end

  defp role_sysctls do
    @role_defaults |> YamlElixir.read_from_file!() |> Map.fetch!("lagrange_sysctls")
  end

  defp tool_spec({tool, pin}) do
    {exe, command, depth} =
      Map.get_lazy(@tools, tool, fn ->
        exe = tool |> String.split(["/", ":"]) |> List.last()
        {exe, exe <> " --version", :whole}
      end)

    "tool|#{exe}|#{needle(pin, depth)}|#{pin}|#{command}"
  end

  defp needle(pin, :major), do: pin |> String.split(".") |> hd()
  defp needle(pin, :before_otp), do: pin |> String.split("-otp") |> hd()
  defp needle(pin, :whole), do: pin

  defp account_specs(account, specs) do
    name = account["name"]

    repos =
      for repo <- account["repos"] || [], row = specs.repos[repo], row != nil do
        mirror = Path.join(specs.mirrors, repo <> ".git")
        path = row["path"] || "~/loops/#{repo}"

        [
          "mirror|#{repo}|#{mirror}",
          "clone|#{repo}|#{path}",
          "skill|#{repo}|#{path}|#{@skill}",
          "unit|#{repo}|#{path}|#{account["watch"] == true}"
        ]
      end

    specs.pins ++
      [
        "inotify",
        "bwrap",
        "database|lagrange_loop_#{name}",
        "docker",
        "buildx",
        "exe|socat",
        "archive|phx_new",
        "test-server",
        "agent"
      ] ++ List.flatten(repos)
  end

  @lagrange_as "/usr/local/bin/lagrange-as"

  defp probe(config, root, host_name, host, account, specs, deps) do
    name = account["name"]
    script = File.read!(@script)

    argv =
      [
        "sudo",
        "-n",
        @lagrange_as,
        name,
        "sh",
        "-c",
        script,
        "probe",
        name,
        specs.floor,
        specs.port
      ] ++
        account_specs(account, specs)

    case Remote.read(config, root, host_name, argv, Keyword.put(deps, :into, "")) do
      {:ok, output, status} -> rows(output, status, name, host.name)
      {:error, message} -> Mix.raise("host.probe: #{message}")
    end
  end

  defp rows(output, status, account, host) do
    parsed =
      for line <- String.split(output, "\n"),
          [_, state, item, detail] <- [Regex.run(~r/\A(ok|warn|fail) (\S+) ?(.*)\z/, line)],
          do: Report.item(state, item, detail, next(state, item, account, host))

    cond do
      parsed != [] ->
        parsed

      status == 0 ->
        [
          Report.item(
            "fail",
            "#{account}:probe",
            "the probe printed no row",
            next("fail", "", account, host)
          )
        ]

      true ->
        detail = output |> String.trim() |> String.split("\n") |> List.last()

        [
          Report.item(
            "fail",
            "#{account}:probe",
            "the probe exited #{status}: #{detail}",
            next("fail", "", account, host)
          )
        ]
    end
  end

  defp next("fail", item, account, host) do
    if String.ends_with?(item, ":agent-cli"),
      do: "sudo -u #{account} -i claude auth login",
      else: "mix host.converge --host #{host}"
  end

  defp next(_state, _item, _account, _host), do: nil
end
