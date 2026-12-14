defmodule Lagrange.Hosting.GatewayFreshHostTest do
  @moduledoc "`sandbox/FR-1564/S1`: `gateway.yml` converges a fresh Ubuntu 26.04 gateway in one run."
  use ExUnit.Case, async: false

  alias LagrangeHost.Playbook

  @moduletag :integration_vm
  @moduletag timeout: :infinity

  @repo Path.expand("../../../../..", __DIR__)
  @fixture Path.expand("../../fixtures/fresh_host", __DIR__)
  @prewarm Path.expand("../../fixtures/fresh_host_prewarm", __DIR__)
  @vm Path.expand("../../support/fresh_host_vm.sh", __DIR__)

  @platform_user_data """
  runcmd:
    - [sh, -c, "useradd --system --home-dir /opt/demo --create-home --shell /bin/bash demo && usermod --add-subuids 300000-365535 --add-subgids 300000-365535 demo"]
    - [systemd-run, --unit=demo-pooler, -p, Restart=always, nc, -lk, "6432"]
    - [sh, -c, "install -d -m 0700 /etc/demo/secrets && umask 077 && for n in RESTIC_PASSWORD BACKUP_ACCESS_KEY_ID BACKUP_SECRET_ACCESS_KEY; do openssl rand -hex 16 > /etc/demo/secrets/$n; done"]
  """

  @product_beam [
    workspace_slots: ".slots",
    wait_boot_timeout_ms: 15_000,
    shutdown_timeout_ms: 5_000,
    probe_timeout_ms: 5_000,
    storage_root: "/var/lib/demo/sandboxes",
    sandbox_uid_range: {2_000, 62_000},
    templates: :any
  ]

  defp vm(args) do
    remote = Enum.map_join(args, " ", &("'" <> String.replace(&1, "'", ~S('\'')) <> "'"))

    System.cmd(
      "sh",
      [
        "-c",
        ~s(ssh -o BatchMode=yes "$1" "flock -o /tmp/lagrange-fresh-host.lock bash -s -- $3" < "$2"),
        "sh"
      ] ++
        [System.fetch_env!("LAGRANGE_CHECK_HOST"), @vm, remote],
      stderr_to_stdout: true
    )
  end

  defp vms_up(root, dir) do
    pubkey = root |> Path.join("id.pub") |> File.read!() |> String.trim()
    {out, status} = vm(["up", dir, pubkey, Base.encode64(@platform_user_data)])
    assert status == 0, out

    for [name, port] <- Regex.scan(~r/^(platform|gateway) (\d+)$/m, out, capture: :all_but_first),
        into: %{},
        do: {name, port}
  end

  defp inventory(root, ports) do
    File.write!(Path.join(root, "ops/ansible/inventory/hosts.yml"), """
    all:
      vars:
        ansible_host: 127.0.0.1
        ansible_user: lagrange
        ansible_ssh_private_key_file: #{Path.join(root, "id")}
        ansible_ssh_common_args: -o ProxyJump=#{System.fetch_env!("LAGRANGE_CHECK_HOST")} -o StrictHostKeyChecking=no
      hosts:
        fresh-platform: {ansible_port: #{ports["platform"]}, lagrange_wg_address: 10.78.0.1, lagrange_wg_endpoint: 10.99.0.1}
        fresh-gw: {ansible_port: #{ports["gateway"]}, lagrange_wg_address: 10.78.0.2, lagrange_wg_endpoint: 10.99.0.2}
      children:
        platform: {hosts: {fresh-platform: {}}}
        gateway: {hosts: {fresh-gw: {}}}
    """)
  end

  defp product(root) do
    File.cp_r!(@fixture, root)
    File.cp_r!(@prewarm, Path.join(root, "prewarm"))

    for file <- ~w(mise.toml mix.lock),
        do: File.cp!(Path.join(@repo, file), Path.join(root, file))

    File.cp!(
      Path.join(LagrangeHost.ansible_dir(), "requirements.yml"),
      Path.join(root, "ops/ansible/requirements.yml")
    )

    File.mkdir_p!(Path.join(root, "deps"))
    File.ln_s!(@repo, Path.join(root, "deps/lagrange"))
    File.ln_s!(Path.join(@repo, "deps/ex_sandbox"), Path.join(root, "deps/ex_sandbox"))
    System.cmd("ssh-keygen", ["-q", "-t", "ed25519", "-N", "", "-f", Path.join(root, "id")])
  end

  defp derive(root) do
    config = LagrangeHost.load(root)

    files =
      Playbook.derive(
        config,
        root,
        [Lagrange.Hosting.Extension],
        Playbook.package_dirs(),
        Playbook.pins(File.read!(Path.join(@repo, "services.env")))
      )

    vars = Path.join(root, "ops/ansible/group_vars/all/extensions.yml")
    File.mkdir_p!(Path.dirname(vars))
    File.write!(vars, files["group_vars/all/extensions.yml"])

    gateway_plays =
      files["site.yml"]
      |> String.split(~r/^(?=- name: )/m)
      |> Enum.drop_while(&(not (&1 =~ ~r/^  hosts: gateway$/m)))

    File.write!(Path.join(root, "ops/ansible/gateway.yml"), Enum.join(gateway_plays))
    LagrangeHost.Tools.ensure(config, root)
    config
  end

  defp play(config, root, playbook, limit, args \\ []) do
    config = %{config | playbook: "ops/ansible/" <> playbook}
    {cmd, argv, opts} = LagrangeHost.converge(config, root, limit: limit, args: args)
    {out, _status} = System.cmd(cmd, argv, opts)

    File.write!(
      Path.join(root, "#{playbook}-#{limit}-#{System.unique_integer([:positive])}.log"),
      out
    )

    recap(out, limit)
  end

  defp recap(out, limit) do
    ~r/^(\S+)\s+: ok=\d+\s+changed=(\d+)\s+unreachable=(\d+)\s+failed=(\d+)/m
    |> Regex.scan(out, capture: :all_but_first)
    |> Enum.filter(fn [host | _] -> limit == "all" or host == limit end)
    |> Enum.map(fn [_ | counts] -> Enum.map(counts, &String.to_integer/1) end)
    |> case do
      [] ->
        {nil, nil, out}

      rows ->
        {rows |> Enum.map(&Enum.at(&1, 0)) |> Enum.sum(),
         rows |> Enum.map(&(Enum.at(&1, 1) + Enum.at(&1, 2))) |> Enum.sum(), out}
    end
  end

  defp failures(out), do: tasks(out, ~r/^(fatal|failed:)/)

  defp tasks(out, outcome) do
    out
    |> String.split("\n")
    |> Enum.filter(&(&1 =~ ~r/^TASK/ or &1 =~ outcome))
    |> Enum.chunk_every(2, 1)
    |> Enum.filter(fn [_ | rest] -> Enum.any?(rest, &(&1 =~ outcome)) end)
    |> Enum.map_join("\n", &Enum.join(&1, "\n"))
    |> case do
      "" -> String.slice(out, -2000, 2000)
      tasks -> tasks
    end
  end

  defp on_gateway(root, ports, command), do: on_vm(root, ports["gateway"], command)

  defp on_vm(root, port, command) do
    System.cmd(
      "ssh",
      ~w(-o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null) ++
        ["-i", Path.join(root, "id"), "-J", System.fetch_env!("LAGRANGE_CHECK_HOST")] ++
        ["-p", port, "lagrange@127.0.0.1", command],
      stderr_to_stdout: true
    )
  end

  defp probe_through_platform(root, ports) do
    path = "/tmp/lgw-#{System.unique_integer([:positive])}.sock"
    on_exit(fn -> File.rm(path) end)
    {:ok, listen} = :gen_tcp.listen(0, [:binary, ifaddr: {:local, path}, active: false])
    spawn_link(fn -> accept(listen, platform_launcher(root, ports, "connect")) end)
    LagrangeTestKit.State.global_config(:ex_sandbox, beam: @product_beam)

    {:ok, client} =
      ExSandbox.Mechanism.Gateway.start_link(socket_path: path, config_keys: [:beam])

    try do
      Lagrange.Hosting.SandboxProbe.probe(ExSandbox.Mechanism.Gateway)
    after
      GenServer.stop(client)
      :gen_tcp.close(listen)
    end
  end

  defp platform_launcher(root, ports, verb) do
    ~w(-T -o BatchMode=yes -o LogLevel=ERROR -o StrictHostKeyChecking=no) ++
      ~w(-o UserKnownHostsFile=/dev/null -i) ++
      [Path.join(root, "id"), "-J", System.fetch_env!("LAGRANGE_CHECK_HOST")] ++
      ["-p", ports["platform"], "lagrange@127.0.0.1"] ++
      [
        "sudo -n -u demo ssh -T -o BatchMode=yes -o LogLevel=ERROR -o StrictHostKeyChecking=accept-new demo-gw@10.99.0.2 -- #{verb}"
      ]
  end

  defp accept(listen, argv) do
    with {:ok, socket} <- :gen_tcp.accept(listen) do
      bridge =
        spawn(fn ->
          receive do
            :go ->
              port =
                Port.open({:spawn_executable, System.find_executable("ssh")}, [
                  :binary,
                  :exit_status,
                  args: argv
                ])

              :ok = :inet.setopts(socket, active: true)
              pump(socket, port)
          end
        end)

      :ok = :gen_tcp.controlling_process(socket, bridge)
      send(bridge, :go)
      accept(listen, argv)
    end
  end

  defp pump(socket, port) do
    receive do
      {:tcp, ^socket, data} ->
        Port.command(port, data)
        pump(socket, port)

      {^port, {:data, data}} ->
        :gen_tcp.send(socket, data)
        pump(socket, port)

      {^port, {:exit_status, _}} ->
        :gen_tcp.close(socket)

      {:tcp_closed, ^socket} ->
        Port.close(port)

      {:tcp_error, ^socket, _reason} ->
        Port.close(port)
    end
  end

  defp tenant_quota(root, ports) do
    {out, 0} =
      on_gateway(
        root,
        ports,
        "sudo -n -u demo-gw mkdir -p /var/lib/demo/tenants/probe-tenant && " <>
          "sudo -n systemctl start demo-tenant-quotas.service && " <>
          "sudo -n xfs_quota -x -c 'report -p -b -N' /var/lib/demo/tenants && " <>
          "! sudo -n -u demo-gw fallocate -l 11G /var/lib/demo/tenants/probe-tenant/over"
      )

    out
  end

  describe "sandbox/FR-1564/S1" do
    @describetag scenario: "sandbox/FR-1564/S1"

    @tag subject: "sandbox/FR-1564/S1"
    test "gateway.yml converges a fresh gateway in one run and changes nothing on the second",
         _context do
      root =
        Path.join(System.tmp_dir!(), "gateway-fresh-host-#{System.unique_integer([:positive])}")

      on_exit(fn -> File.rm_rf!(root) end)
      product(root)
      dir = "/tmp/lagrange-fresh-host-#{System.unique_integer([:positive])}"
      on_exit(fn -> vm(["down", dir]) end)
      ports = vms_up(root, dir)
      inventory(root, ports)
      config = derive(root)

      {_, failed, out} = play(config, root, "ready.yml", "all")
      assert failed == 0, failures(out)

      assert {given, 0} =
               on_gateway(
                 root,
                 ports,
                 "test -e /etc/apparmor.d/bwrap-userns-restrict && readlink -f /etc/resolv.conf && test ! -e /var/lib/demo"
               )

      assert given =~ "/run/systemd/resolve/"

      {_, failed, out} = play(config, root, "platform.yml", "fresh-platform")
      assert failed == 0, failures(out)

      {_, failed, out} =
        play(config, root, "gateway.yml", "fresh-platform", ["--skip-tags", "wireguard_pooler"])

      assert failed == 0, failures(out)

      {_, failed, out} = play(config, root, "gateway.yml", "fresh-gw")
      assert failed == 0, failures(out)

      {changed, failed, out} = play(config, root, "gateway.yml", "fresh-gw")
      assert {changed, failed} == {0, 0}, tasks(out, ~r/^(changed|fatal|failed):/)

      assert {"pong\n", 0} = System.cmd("ssh", platform_launcher(root, ports, "ping"))

      assert {_, 0} =
               on_vm(root, ports["platform"], "timeout 5 bash -c '</dev/tcp/10.78.0.2/4369'"),
             "the platform reaches the gateway's epmd over the link"

      assert {:ok, _root} = probe_through_platform(root, ports)
      assert tenant_quota(root, ports) =~ "10485760"
    end
  end
end
