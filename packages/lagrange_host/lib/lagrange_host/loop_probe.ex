defmodule LagrangeHost.LoopProbe do
  @moduledoc """
  `mix host.probe --loop` (`deployment/FR-251`): what a loop run would miss, read over SSH
  as the loop owner and changing nothing.

  One script, `priv/bin/probe-loop.sh`, is sent through `LagrangeHost.Remote` with
  `sudo -n /usr/local/bin/lagrange-as ACCOUNT sh -c SCRIPT` as the owner, which sets the owner's `HOME` and the pinned toolchain without a login shell to re-expand the arguments. It prints `ok|warn|fail ACCOUNT:ITEM DETAIL` rows,
  which this module turns into `LagrangeHost.Report` items. What the script compares with
  comes from the declaration: the `[tools]` pins of the repository's `mise.toml`, the floor of
  `fs.inotify.max_user_watches` the `confinement` role sets (the inventory's
  `lagrange_sysctls` over the role's default), the mirrors, the repositories and the Claude accounts.
  A Claude account row naming another Unix `user` is that user's default sign-in, which the
  owner cannot read, so a second run of the script as that user asks its agent CLI alone.
  """
  @moduledoc tier: :internal

  alias LagrangeHost.Inventory
  alias LagrangeHost.LoopPins
  alias LagrangeHost.Remote
  alias LagrangeHost.Report

  @script Path.join(LagrangeHost.priv(), "bin/probe-loop.sh")
  @role_defaults Path.join(LagrangeHost.priv(), "ansible/roles/confinement/defaults/main.yml")
  @loop_defaults Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/defaults/main.yml")
  @watches "fs.inotify.max_user_watches"
  @skill "lagrange-lane-protocol"
  @source_file "/etc/lagrange/lagrange-source"

  # The executable and the version command a pinned tool is read with, and how much of the
  # pin the command reports. A tool not listed is read as `<last segment> --version`.
  @erl ~S|erl -noshell -eval 'io:format("~s~n", [erlang:system_info(otp_release)]), halt().'|
  @tools %{
    "erlang" => {"erl", @erl, :major},
    "elixir" => {"elixir", "elixir --version", :before_otp}
  }

  @doc """
  The items for the loop owner, one `OWNER:ITEM` row each, then one `USER:agent-cli:USER`
  row per pool user. `opts` take `:host`; `deps` go to `LagrangeHost.Remote.read/5`.
  """
  @spec items(LagrangeHost.config(), Path.t(), keyword(), keyword()) :: [Report.item()]
  def items(config, root, opts, deps) do
    host = host!(config, root, opts[:host])

    with {:ok, rows} <- Inventory.loop_rows(config, root),
         {:ok, pins} <- LoopPins.read(root) do
      specs = specs(config, root, rows, pins)
      owner = rows.owner["name"]
      users = for %{"user" => user} <- rows.claude, user != owner, uniq: true, do: user
      read = &probe(config, root, opts[:host], host, &1, &2, specs, deps)

      read.(owner, account_specs(owner, specs)) ++
        Enum.flat_map(users, &read.(&1, ["agent|#{&1}|"]))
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

  # The fixed part of the script's arguments: floor and database port, then one spec per check.
  defp specs(config, root, rows, pins) do
    sysctls = Inventory.loop_var(config, root, "lagrange_sysctls") || role_sysctls()
    floor = sysctls[@watches] || role_sysctls()[@watches]
    port = Inventory.loop_var(config, root, "lagrange_loop_db_port") || 5432
    mirrors = Inventory.loop_var(config, root, "lagrange_loop_mirror_root") || "/srv/git"
    record = Inventory.loop_var(config, root, "lagrange_loop_source_file") || @source_file
    source = LagrangeHost.Source.read(root, LagrangeHost.Source.checkout(), %{})

    browser =
      Inventory.loop_var(config, root, "lagrange_browser_rel") ||
        loop_default("lagrange_browser_rel")

    %{
      floor: to_string(floor),
      port: to_string(port),
      mirrors: mirrors,
      repos: Map.new(rows.repos, &{&1["name"], &1}),
      claude: rows.claude,
      pins: Enum.map(pins, &tool_spec/1),
      source: "source|#{record}|#{source.commit}|#{source.ref}",
      browser: browser_spec(rows.repos, browser)
    }
  end

  # A host whose rows name `assets` runs browser tests: its probe starts the installed headless shell once
  # (`deployment/FR-499`).
  defp browser_spec(repos, rel) do
    if Enum.any?(repos, &(&1["assets"] not in [nil, ""])), do: ["browser|#{rel}"], else: []
  end

  defp loop_default(name), do: @loop_defaults |> YamlElixir.read_from_file!() |> Map.fetch!(name)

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

  defp account_specs(name, specs) do
    repos =
      for {repo, row} <- Enum.sort(specs.repos) do
        mirror = Path.join(specs.mirrors, repo <> ".git")
        path = row["path"] || "~/loops/#{repo}"

        [
          "mirror|#{repo}|#{mirror}",
          "clone|#{repo}|#{path}",
          "skill|#{repo}|#{path}|#{@skill}",
          "unit|#{repo}|#{path}|#{row["watch"] == true}"
        ] ++ if(row["prepush"] == true, do: ["proof|#{repo}|#{mirror}"], else: [])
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
        specs.source
      ] ++
      specs.browser ++
      agents(name, Enum.filter(specs.claude, &(&1["user"] in [nil, name]))) ++
      List.flatten(repos)
  end

  # One `agent` spec per Claude account: its directory, empty for the owner's default sign-in.
  defp agents(owner, []), do: ["agent|#{owner}|"]

  defp agents(owner, claude) do
    for row <- claude do
      dir =
        cond do
          row["dir"] -> row["dir"]
          (row["user"] || row["name"]) == owner -> ""
          true -> "~/.config/lagrange/claude/#{row["name"]}"
        end

      "agent|#{row["name"] || row["user"]}|#{dir}"
    end
  end

  @lagrange_as "/usr/local/bin/lagrange-as"

  defp probe(config, root, host_name, host, name, checks, specs, deps) do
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
      ] ++ checks

    case Remote.read(config, root, host_name, argv, Keyword.put(deps, :into, "")) do
      {:ok, output, status} -> rows(output, status, name, host.name)
      {:error, message} -> Mix.raise("host.probe: #{message}")
    end
  end

  defp rows(output, status, account, host) do
    parsed =
      for line <- String.split(output, "\n"),
          [_, state, item, detail] <- [Regex.run(~r/\A(ok|warn|fail) (\S+) ?(.*)\z/, line)],
          do: Report.item(state, item, detail, next(state, item, detail, account, host))

    cond do
      parsed != [] ->
        parsed

      status == 0 ->
        [
          Report.item(
            "fail",
            "#{account}:probe",
            "the probe printed no row",
            next("fail", "", "", account, host)
          )
        ]

      true ->
        detail = output |> String.trim() |> String.split("\n") |> List.last()

        [
          Report.item(
            "fail",
            "#{account}:probe",
            "the probe exited #{status}: #{detail}",
            next("fail", "", "", account, host)
          )
        ]
    end
  end

  defp next("fail", item, detail, account, host) do
    if String.contains?(item, ":agent-cli"),
      do: "sudo -u #{account} -i #{signin(detail)}claude /login",
      else: "mix host.converge --host #{host}"
  end

  defp next(_state, _item, _detail, _account, _host), do: nil

  defp signin(detail) do
    case Regex.run(~r/ signed out in (\S+)\z/, detail) do
      [_, dir] -> "env CLAUDE_CONFIG_DIR=#{dir} "
      nil -> ""
    end
  end
end
