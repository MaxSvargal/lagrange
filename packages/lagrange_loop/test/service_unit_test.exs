defmodule Lagrange.Loop.ServiceUnitTest do
  # protects: the OS service runs the command a person runs: `setup`
  # writes one unit whose command is `mix lagrange.loop watch` in the
  # checkout with only MIX_ENV, PATH, LAGRANGE_LOOP_HOST and the
  # credentials file, prints how to enable it and never enables it; on
  # `none` it writes nothing and names `watch --detach`; a systemd unit
  # sets umask 0002 so a pool user shares its files.
  use Lagrange.Loop.Case, async: false

  import LagrangeTestKit.Env, only: [with_env: 1]

  defp mix_loop(root, args) do
    LagrangeTestKit.Shell.capture()
    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(args) end)
  end

  defp printed do
    receive do
      {:mix_shell, :info, [line]} -> [line | printed()]
    after
      0 -> []
    end
  end

  # A host whose PATH starts with service-manager stubs that record every
  # call, so a `setup` that enabled its unit leaves a record.
  defp host!(dir, service) do
    home = Path.join(dir, "home")
    bin = Path.join(dir, "bin")
    calls = Path.join(dir, "service_manager_calls")
    File.mkdir_p!(home)
    File.mkdir_p!(bin)

    for manager <- ~w(systemctl launchctl loginctl) do
      stub = Path.join(bin, manager)
      File.write!(stub, "#!/bin/sh\necho \"#{manager} $*\" >> #{calls}\n")
      File.chmod!(stub, 0o755)
    end

    profile = Path.join(dir, "loop_host.exs")
    File.write!(profile, "[name: \"staging\", service: :#{service}]")
    path = bin <> ":" <> System.get_env("PATH")
    with_env(%{"LAGRANGE_LOOP_HOST" => profile, "HOME" => home, "PATH" => path})
    %{home: home, calls: calls, profile: profile, path: path}
  end

  defp files(dir),
    do: dir |> Path.join("**") |> Path.wildcard(match_dot: true) |> Enum.filter(&File.regular?/1)

  @tag scenario: "coding-loop/FR-141/S1"
  test "on a systemd host, setup writes one user unit running watch and enables nothing", %{
    dir: dir
  } do
    root = repo!(dir, %{})
    host = host!(dir, :systemd)

    mix_loop(root, ["setup"])
    lines = printed()

    assert [unit] = files(host.home)

    assert unit ==
             Path.join([host.home, ".config", "systemd", "user", "lagrange-loop-product.service"])

    body = File.read!(unit)

    directives =
      for line <- String.split(body, "\n"),
          [k, v] <- [String.split(line, "=", parts: 2)],
          do: {k, v}

    [exec] = for {"ExecStart", v} <- directives, do: v
    [mix | args] = String.split(exec, " ")
    assert Path.basename(mix) == "mix"
    assert args == ["lagrange.loop", "watch"]

    assert [root] == for({"WorkingDirectory", v} <- directives, do: v)

    env =
      for {"Environment", v} <- directives,
          do: v |> String.trim("\"") |> String.split("=", parts: 2) |> hd()

    assert env == ["MIX_ENV", "PATH", "LAGRANGE_LOOP_HOST"]
    assert "Environment=\"LAGRANGE_LOOP_HOST=#{host.profile}\"" in String.split(body, "\n")

    assert ["-" <> Path.join([host.home, ".config", "lagrange", "loop.env"])] ==
             for({"EnvironmentFile", v} <- directives, do: v)

    other_env =
      for {k, _} <- directives,
          String.contains?(k, "Environment"),
          k not in ["Environment", "EnvironmentFile"],
          do: k

    assert other_env == []

    assert Enum.any?(lines, &(&1 =~ unit))

    assert Enum.any?(
             lines,
             &(&1 =~ "systemctl --user enable --now lagrange-loop-product.service")
           )

    refute File.exists?(host.calls)
  end

  test "on a launchd host, setup writes one user agent running watch", %{dir: dir} do
    root = repo!(dir, %{})
    host = host!(dir, :launchd)

    mix_loop(root, ["setup"])
    lines = printed()

    assert [plist] = files(Path.join(host.home, "Library/LaunchAgents"))
    body = File.read!(plist)

    [args] =
      Regex.run(~r{<key>ProgramArguments</key>\s*<array>(.*?)</array>}s, body,
        capture: :all_but_first
      )

    [mix | rest] =
      Regex.scan(~r{<string>(.*?)</string>}, args, capture: :all_but_first) |> List.flatten()

    assert Path.basename(mix) == "mix"
    assert rest == ["lagrange.loop", "watch"]

    [vars] =
      Regex.run(~r{<key>EnvironmentVariables</key>\s*<dict>(.*?)</dict>}s, body,
        capture: :all_but_first
      )

    assert Regex.scan(~r{<key>(.*?)</key>}, vars, capture: :all_but_first) |> List.flatten() ==
             ["MIX_ENV", "PATH", "LAGRANGE_LOOP_HOST"]

    assert body =~ "<key>WorkingDirectory</key>\n  <string>#{root}</string>"
    assert Enum.any?(lines, &(&1 =~ "launchctl bootstrap gui/$(id -u) #{plist}"))
    refute File.exists?(host.calls)
  end

  @tag scenario: "coding-loop/FR-240/S11"
  test "on a systemd host, the unit writes group-writable files", %{dir: dir} do
    root = repo!(dir, %{})
    host = host!(dir, :systemd)

    mix_loop(root, ["setup"])
    assert [unit] = files(host.home)
    [_, service] = String.split(File.read!(unit), "[Service]\n")
    [service | _] = String.split(service, "\n[")
    assert "UMask=0002" in String.split(service, "\n")
  end

  defp exe!(file, body) do
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, body)
    File.chmod!(file, 0o755)
    file
  end

  defp exec_start(file) do
    [exec] = for "ExecStart=" <> v <- String.split(File.read!(file), "\n"), do: v
    exec
  end

  defp unit_path(file) do
    [path] =
      for "Environment=\"PATH=" <> v <- String.split(File.read!(file), "\n"),
          do: String.trim_trailing(v, "\"")

    String.split(path, ":")
  end

  @tag scenario: "coding-loop/FR-2228/S1"
  test "setup's unit runs the running Elixir's mix, never the wrapper first on PATH", %{dir: dir} do
    root = repo!(dir, %{})
    host = host!(dir, :systemd)
    wrapper = exe!(Path.join(dir, "local/bin/mix"), "#!/bin/sh\nexit 1\n")
    exe!(Path.join(dir, "install/bin/mix"), "#!/bin/sh\nexit 0\n")
    exe!(Path.join(dir, "install/bin/elixir"), "#!/bin/sh\nexit 0\n")

    with_env(%{
      "PATH" => Enum.join([Path.dirname(wrapper), Path.join(dir, "install/bin"), host.path], ":")
    })

    mix_loop(root, ["setup"])

    assert [unit] = files(host.home)
    toolchain = Path.expand("../../bin", to_string(:code.lib_dir(:elixir)))
    assert exec_start(unit) == Path.join(toolchain, "mix") <> " lagrange.loop watch"
    assert hd(unit_path(unit)) == Path.dirname(wrapper)
    assert toolchain in unit_path(unit)
  end

  @tag scenario: "coding-loop/FR-2228/S1"
  test "the unit's mix is the install's, and its PATH keeps the wrapper first", %{dir: dir} do
    profile = %Lagrange.Loop.HostProfile{
      service: :systemd,
      checkout: Path.join(dir, "product"),
      path: Path.join(dir, "loop_host.exs")
    }

    wrapper = exe!(Path.join(dir, "local/bin/mix"), "#!/bin/sh\nexit 1\n")
    mix = exe!(Path.join(dir, "install/bin/mix"), "#!/bin/sh\nexit 0\n")
    exe!(Path.join(dir, "install/bin/elixir"), "#!/bin/sh\nexit 0\n")
    path = Path.dirname(wrapper) <> ":" <> Path.dirname(mix)

    {:ok, unit, _} =
      Lagrange.Loop.ServiceUnit.write(
        profile,
        %{"HOME" => Path.join(dir, "home"), "PATH" => path},
        Path.join(dir, "install/lib/elixir")
      )

    assert exec_start(unit) == mix <> " lagrange.loop watch"
    assert unit_path(unit) == [Path.dirname(wrapper), Path.dirname(mix)]
  end

  @tag scenario: "coding-loop/FR-2228/S2"
  test "with no mix beside the running Elixir, no unit is written", %{dir: dir} do
    profile = %Lagrange.Loop.HostProfile{
      service: :systemd,
      checkout: Path.join(dir, "product"),
      path: Path.join(dir, "loop_host.exs")
    }

    home = Path.join(dir, "home")
    wrapper = exe!(Path.join(dir, "local/bin/mix"), "#!/bin/sh\nexit 1\n")

    assert {:error, reason} =
             Lagrange.Loop.ServiceUnit.write(
               profile,
               %{"HOME" => home, "PATH" => Path.dirname(wrapper)},
               Path.join(dir, "gone/lib/elixir")
             )

    assert reason =~ "no `mix` and `elixir` in #{Path.join(dir, "gone/bin")}"
    refute File.exists?(home)
  end

  @tag scenario: "coding-loop/FR-141/S2"
  test "with no service manager, setup writes nothing and names watch --detach", %{dir: dir} do
    root = repo!(dir, %{})
    host = host!(dir, :none)

    mix_loop(root, ["setup"])
    lines = printed()

    assert files(host.home) == []
    assert Enum.any?(lines, &(&1 =~ "mix lagrange.loop watch --detach"))
    refute File.exists?(host.calls)
  end
end
