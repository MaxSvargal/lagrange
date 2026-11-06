defmodule LagrangeHost.SlotRpcTest do
  @moduledoc "`deployment/FR-086/S3`: an operator's `bin/<product> rpc` beside a slot started on its rendered files."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @templates Path.join(LagrangeHost.package_roles(), "platform/templates")
  @defaults "@" <> Path.join(LagrangeHost.package_roles(), "platform/defaults/main.yml")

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

    asked = System.monotonic_time(:millisecond)

    assert {out, 0} =
             System.cmd(
               bin,
               [
                 "rpc",
                 "IO.inspect({node(), Application.get_env(:kernel, :sync_nodes_optional)})"
               ],
               env: Map.to_list(env),
               stderr_to_stdout: true
             )

    assert System.monotonic_time(:millisecond) - asked < 1_500
    assert out =~ ~s({:"#{product}_a@127.0.0.1", [:"#{product}_b@127.0.0.1"]})
  end

  defp build_release(dir) do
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

  defp await_started(server, seen) do
    if seen =~ "demo started" do
      :ok
    else
      assert_receive {^server, {:data, data}}, 30_000, "the slot node never started: #{seen}"
      await_started(server, seen <> data)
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
