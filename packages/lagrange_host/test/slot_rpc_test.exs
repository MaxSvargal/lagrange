defmodule LagrangeHost.SlotRpcTest do
  @moduledoc "`deployment/FR-086/S3`, `deployment/FR-272`: `bin/<product> rpc` beside a slot started on its rendered files."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @templates Path.join(LagrangeHost.package_roles(), "platform/templates")
  @defaults "@" <> Path.join(LagrangeHost.package_roles(), "platform/defaults/main.yml")
  @health Path.join(LagrangeHost.priv(), "bin/host-health.sh")

  @observability """
  defmodule Lagrange.Observability do
    def firing_alerts!("", authorize?: false), do: [%{rule: "disk_full", fired_at: "then"}]
  end
  """

  @moduletag timeout: 300_000

  @tag subject: "deployment/FR-086/S3"
  test "rpc runs beside the slot node and skips the wait its peer costs the node", %{
    tmp_dir: dir
  } do
    bin = build_release(dir)
    product = "demo#{System.unique_integer([:positive])}"
    dist = free_port()
    env = Map.put(slot_env(dir, product, dist), "RELEASE_DISTRIBUTION", "name")

    booted = System.monotonic_time(:millisecond)

    server =
      Port.open({:spawn_executable, bin}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        args: ["start"],
        env: Enum.map(env, fn {k, v} -> {~c"#{k}", ~c"#{v}"} end)
      ])

    {:os_pid, pid} = Port.info(server, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-9", "#{pid}"], stderr_to_stdout: true) end)

    await_started(server, "")
    assert System.monotonic_time(:millisecond) - booted >= 2_000
    assert registered_port(dir, "#{product}_a") == dist

    # Net of a same-run baseline: the same `rpc` without the node's flags,
    # before and after the slot's own. A client that took the slot's
    # `RELEASE_VM_ARGS` would wait out the 2 s peer wait on top of what a
    # loaded host costs both runs alike.
    clean = Map.merge(env, %{"RELEASE_VM_ARGS" => nil, "ERL_FLAGS" => nil})
    assert {_, 0, before} = rpc(bin, clean)
    assert {out, 0, slot} = rpc(bin, env)
    assert {_, 0, later} = rpc(bin, clean)

    assert slot < max(before, later) + 1_000,
           "the slot's rpc took #{slot} ms against #{before} and #{later} ms clean"

    assert out =~ ~s({:"#{product}_a@127.0.0.1", [:"#{product}_b@127.0.0.1"]})
  end

  @tag scenario: "deployment/FR-272/S1"
  test "the cutover's health check answers beside a slot whose environment pins the node's port",
       %{tmp_dir: dir} do
    bin = build_release(dir, @observability)
    product = "demo#{System.unique_integer([:positive])}"
    dist = free_port()
    pin = "-kernel inet_dist_listen_min #{dist} inet_dist_listen_max #{dist}"

    env =
      slot_env(dir, product, dist)
      |> Map.merge(%{"RELEASE_DISTRIBUTION" => "name", "ERL_FLAGS" => pin})

    server =
      Port.open({:spawn_executable, bin}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        args: ["start"],
        env: Enum.map(env, fn {k, v} -> {~c"#{k}", ~c"#{v}"} end)
      ])

    {:os_pid, pid} = Port.info(server, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-9", "#{pid}"], stderr_to_stdout: true) end)
    await_started(server, "")

    root = bin |> Path.dirname() |> Path.dirname()
    deployed = Path.join(dir, "deployed")
    File.mkdir_p!(deployed)
    File.ln_s!(root, Path.join(deployed, "slot-a"))
    File.ln_s!(root, Path.join(deployed, "current"))

    slot = for {k, v} <- env, do: ~s(#{k}="#{v}"\n)
    File.write!(Path.join(dir, "etc/slot-a.env"), slot)
    File.write!(Path.join(dir, "accounts.env"), "LAGRANGE_SERVE_USER=serve\n")
    stubs = Path.join(dir, "stubs")
    File.mkdir_p!(stubs)
    stub(stubs, "systemctl", "#!/bin/sh\nexit 0\n")
    stub(stubs, "as", "#!/bin/sh\n[ \"$1\" = -n ] && shift\nshift 2\nexec \"$@\"\n")

    assert {out, 0} =
             System.cmd(@health, ["alerts"],
               env: [
                 {"PATH", stubs <> ":" <> System.get_env("PATH")},
                 {"LAGRANGE_PRODUCT", "demo"},
                 {"LAGRANGE_DEPLOYED", deployed},
                 {"LAGRANGE_SLOT_ENV", Path.join(dir, "etc")},
                 {"LAGRANGE_ENV_FILE", Path.join(dir, "absent.env")},
                 {"LAGRANGE_ACCOUNTS_ENV", Path.join(dir, "accounts.env")},
                 {"LAGRANGE_AS_PATH", Path.join(stubs, "as")}
               ],
               stderr_to_stdout: true
             )

    assert out == "disk_full fired then\n"
  end

  test "a slot node that exits at boot ends the wait at once with what it printed", %{
    tmp_dir: dir
  } do
    bin = build_release(dir)
    product = "demo#{System.unique_integer([:positive])}"
    vm_args = Path.join(dir, "bad.vm.args")
    File.write!(vm_args, "+Zbogus\n")
    env = Map.put(slot_env(dir, product, free_port()), "RELEASE_VM_ARGS", vm_args)

    server =
      Port.open({:spawn_executable, bin}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        args: ["start"],
        env: Enum.map(env, fn {k, v} -> {~c"#{k}", ~c"#{v}"} end)
      ])

    error = assert_raise ExUnit.AssertionError, fn -> await_started(server, "") end

    # The exit, not the seconds: a wait that ignored it would meet the test's
    # timeout instead.
    assert error.message =~ "exited"
  end

  # `bin/<product> rpc` printing the node and its peers: the output, the
  # exit status and the milliseconds it took.
  defp rpc(bin, env) do
    asked = System.monotonic_time(:millisecond)

    {out, status} =
      System.cmd(
        bin,
        ["rpc", "IO.inspect({node(), Application.get_env(:kernel, :sync_nodes_optional)})"],
        env: Map.to_list(env),
        stderr_to_stdout: true
      )

    {out, status, System.monotonic_time(:millisecond) - asked}
  end

  defp stub(dir, name, body) do
    File.write!(Path.join(dir, name), body)
    File.chmod!(Path.join(dir, name), 0o755)
  end

  defp build_release(dir, extra \\ nil) do
    project = Path.join(dir, "demo")
    File.mkdir_p!(project)

    File.write!(Path.join(project, "mix.exs"), """
    defmodule Demo.MixProject do
      use Mix.Project
      def project, do: [app: :demo, version: "0.1.0"]
      def application, do: [mod: {Demo, []}]
    end
    """)

    File.mkdir_p!(Path.join(project, "lib"))

    if extra, do: File.write!(Path.join(project, "lib/extra.ex"), extra)

    File.write!(Path.join(project, "lib/demo.ex"), """
    defmodule Demo do
      use Application
      def start(_type, _args) do
        IO.puts("demo started")
        Supervisor.start_link([], strategy: :one_for_one)
      end
    end
    """)

    clean = for {k, _} <- System.get_env(), String.starts_with?(k, "MIX_"), do: {k, nil}

    {out, status} =
      System.cmd("mix", ["release", "--quiet"],
        cd: project,
        env: clean ++ [{"MIX_ENV", "prod"}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    Path.join(project, "_build/prod/rel/demo/bin/demo")
  end

  defp slot_env(dir, product, dist) do
    etc = Path.join(dir, "etc")
    File.mkdir_p!(etc)

    table =
      JSON.encode!(%{
        "lagrange_default_slot_table" => %{
          "a" => %{"port_base" => 4000, "dist_port" => dist},
          "b" => %{"port_base" => 4100, "dist_port" => dist + 1}
        }
      })

    for src <- Path.wildcard(Path.join(@templates, "slot.*.j2")) do
      dest =
        Path.join(etc, "slot-a." <> (src |> Path.basename(".j2") |> String.trim_leading("slot.")))

      vars = [@defaults, table, "lagrange_product=#{product}", "lagrange_slot=a"]
      {out, status} = System.cmd(@render, [src, dest | vars], stderr_to_stdout: true)
      assert status == 0, out
    end

    etc
    |> Path.join("slot-a.env")
    |> File.read!()
    |> String.replace("/etc/#{product}/", etc <> "/")
    |> environment_file()
  end

  defp environment_file(text) do
    for line <- String.split(text, "\n"),
        [key, value] <- [String.split(line, "=", parts: 2)],
        not String.starts_with?(key, "#"),
        into: %{} do
      {key, value |> String.trim(~S(")) |> String.replace(~S(\"), ~S("))}
    end
  end

  # Ends on the node's readiness line or on its exit, whichever comes first (design D5);
  # the ceiling is the test's own timeout, not a second fixed time in here.
  defp await_started(server, seen) do
    if seen =~ "demo started" do
      :ok
    else
      receive do
        {^server, {:data, data}} ->
          await_started(server, seen <> data)

        {^server, {:exit_status, status}} ->
          flunk("the slot node exited with #{status} before it started: #{seen}")
      end
    end
  end

  defp registered_port(dir, name) do
    [epmd] = Path.wildcard(Path.join(dir, "demo/_build/prod/rel/demo/erts-*/bin/epmd"))
    {names, _} = System.cmd(epmd, ["-names"], stderr_to_stdout: true)
    [_, port] = Regex.run(~r/^name #{name} at port (\d+)$/m, names) || flunk(names)
    String.to_integer(port)
  end

  defp free_port do
    {:ok, socket} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
    {:ok, port} = :inet.port(socket)
    :gen_tcp.close(socket)
    port
  end
end
