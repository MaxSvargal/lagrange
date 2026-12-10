defmodule Lagrange.Hosting.GatewayWorkspaceServiceTest do
  @moduledoc "`sandbox/FR-1559`: the gateway role runs the workspace service and the launch key reaches it with `connect workspace`."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @role Path.expand("../../../priv/ansible/roles/gateway", __DIR__)
  @gateway_unit Path.expand(
                  "../../../priv/ansible/roles/sandbox_confinement/templates/ex-sandbox-gateway.service.j2",
                  __DIR__
                )
  @vars [
    "lagrange_product=acme",
    "lagrange_gateway_account=acme-gw",
    "lagrange_gateway_uid=997",
    "lagrange_gateway_root=/opt/acme/gateway",
    "lagrange_gateway_workspace=/var/lib/acme/tenants",
    "lagrange_gateway_launcher=/usr/local/libexec/ex-sandbox-launcher"
  ]

  defp render(dir, template, extra \\ []) do
    dest = Path.join(dir, Path.basename(template, ".j2"))

    {out, status} =
      System.cmd(
        @render,
        [template, dest, "@" <> Path.join(@role, "defaults/main.yml")] ++ @vars ++ extra,
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    dest
  end

  defp values(lines, key) do
    for line <- lines, [^key, value] <- [String.split(line, "=", parts: 2)], do: value
  end

  defp executable(path, body) do
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
    path
  end

  defp modules do
    @role
    |> Path.join("defaults/main.yml")
    |> YamlElixir.read_from_file!()
    |> Map.fetch!("lagrange_gateway_workspace_modules")
  end

  defp install(dir) do
    ebin = Path.join(dir, "ebin")
    File.mkdir_p!(ebin)

    for entry <- modules() do
      [_app, module] = String.split(entry, "/")
      beam = module |> String.to_atom() |> :code.which() |> to_string()
      File.cp!(beam, Path.join(ebin, module <> ".beam"))
    end

    File.cp!(
      Path.join(@role, "files/workspace-service.exs"),
      Path.join(dir, "workspace-service.exs")
    )

    Path.join(dir, "workspace-service.exs")
  end

  defp start_service(script, socket, tenants) do
    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        args: [script, socket, tenants]
      ])

    on_exit(fn ->
      case Port.info(port, :os_pid) do
        {:os_pid, pid} -> System.cmd("kill", [to_string(pid)])
        nil -> :ok
      end
    end)

    wait_for(socket, port, 200)
  end

  defp wait_for(socket, port, 0), do: flunk("no #{socket}: #{inspect(drain(port))}")

  defp wait_for(socket, port, tries) do
    if File.exists?(socket) do
      :ok
    else
      Process.sleep(50)
      wait_for(socket, port, tries - 1)
    end
  end

  defp drain(port) do
    receive do
      {^port, {:data, data}} -> data <> drain(port)
      {^port, {:exit_status, status}} -> "exit #{status}"
    after
      0 -> ""
    end
  end

  defp short_socket do
    path = "/tmp/gws-#{System.unique_integer([:positive])}/workspace.sock"
    on_exit(fn -> File.rm_rf(Path.dirname(path)) end)
    path
  end

  defp ask(socket, ref, request) do
    :ok = :gen_tcp.send(socket, :erlang.term_to_binary({ref, request}))
    {:ok, frame} = :gen_tcp.recv(socket, 0, 15_000)
    :erlang.binary_to_term(frame)
  end

  test "the service runs from the role's beams alone and answers files, git and runs", %{
    tmp_dir: dir
  } do
    script = install(Path.join(dir, "service"))
    tenants = Path.join(dir, "tenants")
    root = Path.join([tenants, "t-1", "workspaces", "dev"])
    socket_path = short_socket()
    start_service(script, socket_path, tenants)

    {:ok, socket} =
      :gen_tcp.connect({:local, socket_path}, 0, [:binary, packet: 4, active: false])

    assert {1, {:error, {:path_escapes_workspace, [^tenants]}}} =
             ask(socket, 1, {:lstat, tenants, ""})

    assert {2, :ok} = ask(socket, 2, {:mkdir_p, root, ""})
    assert {3, :ok} = ask(socket, 3, {:write, root, "a.txt", "hello\n", nil})
    assert {4, {:ok, "hello\n"}} = ask(socket, 4, {:read, root, "a.txt"})
    assert {5, {_out, 0}} = ask(socket, 5, {:git, root, "", ["init", "-q"], []})
    assert {6, {status, 0}} = ask(socket, 6, {:git, root, "", ["status", "--porcelain"], []})
    assert status =~ "a.txt"

    assert {7, {:ok, %{status: 0, output: "ok\n"}}} =
             ask(socket, 7, {:run, root, ["echo", "ok"], []})

    :ok = :gen_tcp.send(socket, :erlang.term_to_binary({8, {:run, root, ["cat"], [stdin: true]}}))
    :ok = :gen_tcp.send(socket, :erlang.term_to_binary({8, {:stdin, "piped"}}))
    :ok = :gen_tcp.send(socket, :erlang.term_to_binary({8, :stdin_close}))
    assert {:ok, frame} = :gen_tcp.recv(socket, 0, 15_000)
    assert {8, {:output, "piped"}} = :erlang.binary_to_term(frame)
    assert {:ok, frame} = :gen_tcp.recv(socket, 0, 15_000)
    assert {8, {:ok, %{status: 0}}} = :erlang.binary_to_term(frame)
  end

  test "the forced command relays connect workspace to the service and passes every other verb to the launcher",
       %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    log = Path.join(dir, "launcher.log")
    launcher = executable(Path.join(bin, "launcher"), "printf '%s|' \"$@\" > #{log}\n")
    socket_path = short_socket()

    command =
      render(dir, Path.join(@role, "templates/gateway-command.j2"), [
        "lagrange_gateway_launcher=#{launcher}",
        "lagrange_gateway_workspace_socket=#{socket_path}"
      ])

    File.chmod!(command, 0o755)

    run = fn verb, args ->
      System.cmd(command, args, env: [{"SSH_ORIGINAL_COMMAND", verb}], stderr_to_stdout: true)
    end

    assert {_out, 0} = run.("ping", ["/slice", "/usr/bin/systemd-run", "/gw.sock"])
    assert File.read!(log) == "/slice|/usr/bin/systemd-run|/gw.sock|"

    assert {out, 64} = run.("connect workspace", ["/slice"])
    assert out =~ "no workspace socket at #{socket_path}"

    tenants = Path.join(dir, "tenants")
    start_service(install(Path.join(dir, "service")), socket_path, tenants)
    request = :erlang.term_to_binary({1, {:lstat, tenants, ""}})
    stdin = Path.join(dir, "request")
    File.write!(stdin, <<byte_size(request)::32>> <> request)

    {out, 0} =
      System.cmd("sh", ["-c", ~s("$0" "$@" < "$STDIN"), command, "/slice"],
        env: [{"SSH_ORIGINAL_COMMAND", "connect workspace"}, {"STDIN", stdin}]
      )

    <<size::32, answer::binary-size(size)>> = out
    assert {1, {:error, {:path_escapes_workspace, [^tenants]}}} = :erlang.binary_to_term(answer)
  end

  test "the unit runs the service as the gateway account under the gateway unit's wrapper", %{
    tmp_dir: dir
  } do
    unit =
      dir
      |> render(Path.join(@role, "templates/workspace.service.j2"))
      |> File.read!()
      |> String.split("\n", trim: true)

    assert values(unit, "User") == ["acme-gw"]
    assert values(unit, "RequiresMountsFor") == ["/var/lib/acme/tenants"]
    assert "RELEASE_TMP=/run/user/997/acme-workspace" in values(unit, "Environment")
    assert [exec_start] = values(unit, "ExecStart")

    gateway =
      Path.join(dir, "gateway")
      |> tap(&File.mkdir_p!/1)
      |> render(@gateway_unit, [
        "lagrange_gateway_unit_user=acme-gw",
        "lagrange_gateway_unit_uid=997"
      ])
      |> File.read!()
      |> String.split("\n", trim: true)

    [gateway_exec] = values(gateway, "ExecStart")

    assert exec_start =~
             "--map-root-user -- /opt/acme/gateway/current/bin/ex_sandbox_gateway eval "

    assert hd(String.split(exec_start, " -- ")) == hd(String.split(gateway_exec, " -- "))

    assert String.ends_with?(
             exec_start,
             ~s['Code.eval_file("/opt/acme/workspace-service/workspace-service.exs")' ] <>
               "/run/user/997/acme-workspace/workspace.sock /var/lib/acme/tenants"
           )
  end
end
