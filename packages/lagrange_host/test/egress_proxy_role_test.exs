# protects: deployment/FR-2208 the egress_proxy role adopts a hand-made config's proxies on the host into a 0600
# provider file without printing them, templates a credential-free config and an unprivileged unit, changes nothing on
# a second converge and fails closed with nothing to adopt; deployment/FR-2209 the fallback group puts the upstreams
# before the ssh exit, the tunnel unit and the exit host's restricted key; deployment/FR-2211 one env file for the
# steward and the loop group's login shells; deployment/FR-2210/S4 the health pass reads the probe's verdict.
defmodule LagrangeHost.EgressProxyRoleTest do
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [run_play: 4, user: 0]

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @role Path.join(LagrangeHost.package_roles(), "egress_proxy")

  @hand_made """
  mixed-port: 7897
  secret: fixture-controller-secret
  proxies:
    - name: up-a
      type: vless
      server: 192.0.2.11
      port: 443
      uuid: 00000000-0000-4000-8000-00000000000a
    - name: up-b
      type: vless
      server: 192.0.2.12
      port: 443
      uuid: 00000000-0000-4000-8000-00000000000b
  proxy-groups:
    - {name: hand, type: select, proxies: [up-a, up-b]}
  rules:
    - MATCH,hand
  """

  defp group, do: "id" |> System.cmd(["-gn"]) |> elem(0) |> String.trim()

  defp vars(dir, proxy) do
    %{
      "lagrange_egress_proxy" => proxy,
      "lagrange_egress_user" => user(),
      "lagrange_egress_tunnel_user" => user(),
      "lagrange_egress_exit_user" => user(),
      "lagrange_egress_group" => group(),
      "lagrange_egress_tunnel_group" => group(),
      "lagrange_egress_exit_group" => group(),
      "lagrange_egress_file_owner" => user(),
      "lagrange_egress_accounts" => false,
      "lagrange_egress_start" => false,
      "lagrange_egress_binary" => Path.join(dir, "bin/mihomo"),
      "lagrange_egress_etc" => Path.join(dir, "etc/lagrange-egress"),
      "lagrange_egress_home" => Path.join(dir, "var/lagrange-egress"),
      "lagrange_egress_tunnel_home" => Path.join(dir, "var/lagrange-egress-tunnel"),
      "lagrange_egress_exit_home" => Path.join(dir, "var/lagrange-egress-exit"),
      "lagrange_egress_unit_dir" => Path.join(dir, "units"),
      "lagrange_egress_bin_dir" => Path.join(dir, "sbin"),
      "lagrange_egress_env_file" => Path.join(dir, "etc/lagrange/egress.env"),
      "lagrange_egress_profile" => Path.join(dir, "etc/profile.d/lagrange-egress.sh"),
      "lagrange_egress_login_group" => "loopers"
    }
  end

  # A stub mihomo whose config check logs its arguments and refuses a config without a fallback group.
  defp stub!(dir) do
    for sub <- ~w(bin sbin units etc/lagrange etc/profile.d),
        do: File.mkdir_p!(Path.join(dir, sub))

    stub = Path.join(dir, "bin/mihomo")

    File.write!(stub, ~S"""
    #!/bin/sh
    echo "mihomo SAFE_PATHS=$SAFE_PATHS $*" >> "$(dirname "$0")/../mihomo.log"
    while [ $# -gt 0 ]; do [ "$1" = -f ] && f="$2"; shift; done
    grep -q 'type: fallback' "$f"
    """)

    File.chmod!(stub, 0o755)
    hand = Path.join(dir, "hand/config.yaml")
    File.mkdir_p!(Path.dirname(hand))
    File.write!(hand, @hand_made)
    hand
  end

  defp converge(dir, vars, extra \\ %{}) do
    run_play(
      dir,
      Map.merge(vars, extra),
      [%{"ansible.builtin.include_role" => %{"name" => "egress_proxy"}}],
      [{"HTTPS_PROXY", nil}, {"HTTP_PROXY", nil}]
    )
  end

  defp changed(out) do
    [_, n] = Regex.run(~r/localhost\s*:\s*ok=\d+\s+changed=(\d+)/, out)
    String.to_integer(n)
  end

  defp etc(dir, name), do: dir |> Path.join("etc/lagrange-egress") |> Path.join(name)

  defp proxy(hand, exit \\ nil) do
    %{"port" => 7898, "adopt_config" => hand}
    |> then(&if(exit, do: Map.put(&1, "exit", exit), else: &1))
  end

  @exit %{"host" => "exit.example", "ssh_port" => 22, "socks_port" => 1081}

  describe "deployment/FR-2208" do
    @tag scenario: "deployment/FR-2208/S1"
    test "the hand-made config's two proxies move into a 0600 provider file, printed nowhere",
         %{tmp_dir: dir} do
      hand = stub!(dir)
      {out, 0} = converge(dir, vars(dir, proxy(hand)))

      provider = etc(dir, "upstream.yaml")
      {:ok, held} = YamlElixir.read_from_file(provider)
      assert Map.keys(held) == ["proxies"]
      assert Enum.map(held["proxies"], & &1["name"]) == ["up-a", "up-b"]
      assert Enum.map(held["proxies"], & &1["server"]) == ["192.0.2.11", "192.0.2.12"]
      assert Bitwise.band(File.stat!(provider).mode, 0o777) == 0o600

      for value <- [
            "192.0.2.11",
            "00000000-0000-4000-8000-00000000000a",
            "fixture-controller-secret"
          ],
          do: refute(out =~ value, "the converge printed #{value}")

      refute File.read!(provider) =~ "fixture-controller-secret"
      assert File.read!(hand) == @hand_made
    end

    @tag scenario: "deployment/FR-2208/S2"
    test "the main config binds loopback, names the provider and holds no credential; the unit holds no privilege",
         %{tmp_dir: dir} do
      hand = stub!(dir)
      {_out, 0} = converge(dir, vars(dir, proxy(hand)))

      text = File.read!(etc(dir, "config.yaml"))
      {:ok, config} = YamlElixir.read_from_string(text)
      assert config["mixed-port"] == 7898
      assert config["bind-address"] == "127.0.0.1"
      assert config["allow-lan"] == false
      refute Map.has_key?(config, "external-controller")
      refute Map.has_key?(config, "secret")
      refute Map.has_key?(config, "proxies")
      assert config["external-controller-unix"] == "/run/lagrange-egress/controller.sock"
      assert config["proxy-providers"]["upstream"]["path"] == etc(dir, "upstream.yaml")
      for value <- ["192.0.2", "uuid", "fixture-controller-secret"], do: refute(text =~ value)

      log = File.read!(Path.join(dir, "mihomo.log"))
      assert log =~ "SAFE_PATHS=#{etc(dir, "")}"
      assert log =~ " -t -d #{dir}/var/lagrange-egress -f "

      unit = File.read!(Path.join(dir, "units/lagrange-egress-proxy.service"))
      assert unit =~ "\nUser=#{user()}\n"
      assert unit =~ "\nNoNewPrivileges=yes\n"
      assert unit =~ "\nCapabilityBoundingSet=\n"
      assert unit =~ "\nAmbientCapabilities=\n"
      assert unit =~ "\nRestart=always\n"
      assert unit =~ "\nRuntimeDirectoryMode=0750\n"

      default_unit = File.read!(Path.join(@role, "defaults/main.yml"))
      assert default_unit =~ "lagrange_egress_user: lagrange-egress\n"
    end

    @tag scenario: "deployment/FR-2208/S3"
    test "a second converge changes nothing", %{tmp_dir: dir} do
      hand = stub!(dir)
      vars = vars(dir, proxy(hand, @exit))
      {first, 0} = converge(dir, vars)
      assert changed(first) > 0
      provider = File.read!(etc(dir, "upstream.yaml"))
      key = File.read!(Path.join(dir, "var/lagrange-egress-tunnel/.ssh/id_ed25519.pub"))

      {second, 0} = converge(dir, vars)
      assert changed(second) == 0, second
      assert File.read!(etc(dir, "upstream.yaml")) == provider
      assert File.read!(Path.join(dir, "var/lagrange-egress-tunnel/.ssh/id_ed25519.pub")) == key
    end

    @tag scenario: "deployment/FR-2208/S4"
    test "with nothing to adopt and no provider file the converge fails and writes nothing",
         %{tmp_dir: dir} do
      stub!(dir)
      empty = Path.join(dir, "hand/empty.yaml")
      File.write!(empty, "mixed-port: 7897\nrules: []\n")

      {out, status} = converge(dir, vars(dir, %{"port" => 7898, "adopt_config" => empty}))
      assert status != 0
      assert out =~ "nothing to adopt: write #{etc(dir, "upstream.yaml")} by hand"
      refute File.exists?(etc(dir, "upstream.yaml"))
      refute File.exists?(etc(dir, "config.yaml"))
      refute File.exists?(Path.join(dir, "units/lagrange-egress-proxy.service"))
    end
  end

  describe "deployment/FR-2209" do
    @tag scenario: "deployment/FR-2209/S1"
    test "the fallback group uses the two upstreams, then the exit, alive on any status but 403",
         %{tmp_dir: dir} do
      hand = stub!(dir)
      {_out, 0} = converge(dir, vars(dir, proxy(hand, @exit)))

      {:ok, config} = YamlElixir.read_from_file(etc(dir, "config.yaml"))
      assert [group] = config["proxy-groups"]
      assert group["type"] == "fallback"
      assert group["use"] == ["upstream", "exit"]
      assert group["expected-status"] == "100-402/404-599"
      assert group["url"] == "https://api.anthropic.com/v1/messages"
      assert config["rules"] == ["MATCH,egress"]

      for name <- ["upstream", "exit"],
          do:
            assert(
              config["proxy-providers"][name]["health-check"]["expected-status"] ==
                "100-402/404-599"
            )

      {:ok, exit} = YamlElixir.read_from_file(etc(dir, "exit.yaml"))

      assert exit["proxies"] == [
               %{
                 "name" => "exit-exit.example",
                 "type" => "socks5",
                 "server" => "127.0.0.1",
                 "port" => 1081,
                 "udp" => false
               }
             ]
    end

    @tag scenario: "deployment/FR-2209/S2"
    test "the tunnel unit holds the exit, its own key and its options, and the key's public half is printed",
         %{tmp_dir: dir} do
      hand = stub!(dir)
      {out, 0} = converge(dir, vars(dir, proxy(hand, @exit)))

      home = Path.join(dir, "var/lagrange-egress-tunnel")
      unit = File.read!(Path.join(dir, "units/lagrange-egress-tunnel.service"))
      assert unit =~ "\nUser=#{user()}\n"
      assert unit =~ "\nRestart=always\n"

      assert unit =~
               "ExecStart=/usr/bin/ssh -N -D 127.0.0.1:1081 -i #{home}/.ssh/id_ed25519 -p 22 "

      for option <- ~w(ExitOnForwardFailure=yes ServerAliveInterval=15 BatchMode=yes),
          do: assert(unit =~ "-o #{option} ")

      assert unit =~ " #{user()}@exit.example\n"
      assert Bitwise.band(File.stat!(Path.join(home, ".ssh/id_ed25519")).mode, 0o777) == 0o600
      pub = home |> Path.join(".ssh/id_ed25519.pub") |> File.read!() |> String.trim()
      assert String.replace(out, ~r/\s+/, " ") =~ pub
    end

    @tag scenario: "deployment/FR-2209/S3"
    test "the exit host holds the key restricted to port forwarding from its address", %{
      tmp_dir: dir
    } do
      stub!(dir)

      key =
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFixtureFixtureFixtureFixtureFixtureFixture egress"

      vars =
        Map.put(vars(dir, %{}), "lagrange_egress_exit_clients", [
          %{"key" => key, "from" => "192.0.2.10"}
        ])

      {first, 0} = converge(dir, vars)
      keys = File.read!(Path.join(dir, "var/lagrange-egress-exit/.ssh/authorized_keys"))

      assert String.split(keys, "\n", trim: true) |> Enum.reject(&String.starts_with?(&1, "#")) ==
               [
                 ~s(restrict,port-forwarding,command="/bin/false",from="192.0.2.10" ) <> key
               ]

      assert changed(first) > 0
      {second, 0} = converge(dir, vars)
      assert changed(second) == 0, second

      {out, status} =
        converge(dir, vars, %{"lagrange_egress_exit_clients" => [%{"key" => key}]})

      assert status != 0
      assert out =~ "a key without `from` would open from anywhere"

      access = File.read!(Path.join(LagrangeHost.package_roles(), "access/defaults/main.yml"))

      assert access =~
               "[lagrange_egress_exit_user | default('lagrange-egress-exit')] if lagrange_egress_exit_clients"
    end
  end

  describe "deployment/FR-2211" do
    @tag scenario: "deployment/FR-2211/S1"
    test "one env file, read by the steward's drop-in and the loop group's login shells", %{
      tmp_dir: dir
    } do
      hand = stub!(dir)
      {_out, 0} = converge(dir, vars(dir, proxy(hand)))

      env = Path.join(dir, "etc/lagrange/egress.env")

      assert File.read!(env) ==
               "HTTPS_PROXY=http://127.0.0.1:7898\nHTTP_PROXY=http://127.0.0.1:7898\nNO_PROXY=localhost,127.0.0.1,::1\n"

      dropins =
        for unit <- ["lagrange-steward", "lagrange-landing@"],
            do: Path.join(dir, "units/#{unit}.service.d/50-egress.conf")

      for path <- dropins, do: assert(File.read!(path) =~ "\nEnvironmentFile=-#{env}\n")

      profile = Path.join(dir, "etc/profile.d/lagrange-egress.sh")

      File.mkdir_p!(Path.join(dir, "fake"))
      File.write!(Path.join(dir, "fake/id"), "#!/bin/sh\necho \"$FAKE_GROUPS\"\n")
      File.chmod!(Path.join(dir, "fake/id"), 0o755)
      path = Path.join(dir, "fake") <> ":" <> System.get_env("PATH")

      {inside, 0} =
        System.cmd("sh", ["-c", ". #{profile}; echo \"[$HTTPS_PROXY]\""],
          env: [{"HTTPS_PROXY", nil}, {"PATH", path}, {"FAKE_GROUPS", "dev loopers"}]
        )

      {outside, 0} =
        System.cmd("sh", ["-c", ". #{profile}; echo \"[$HTTPS_PROXY]\""],
          env: [{"HTTPS_PROXY", nil}, {"PATH", path}, {"FAKE_GROUPS", "dev loopers-x"}]
        )

      assert inside == "[http://127.0.0.1:7898]\n"
      assert outside == "[]\n"

      {_out, 0} = converge(dir, vars(dir, %{}))
      refute File.exists?(env)
      refute File.exists?(profile)
      for path <- dropins, do: refute(File.exists?(path))
    end
  end

  describe "deployment/FR-2210/S4" do
    @tag scenario: "deployment/FR-2210/S4"
    test "the health service pairs the probe's unit with its status file", %{tmp_dir: dir} do
      units = Path.join(dir, "units")
      File.mkdir_p!(units)
      script = Path.join(dir, "bin/lagrange-health-units")
      File.mkdir_p!(Path.dirname(script))

      health = fn proxy ->
        {_, 0} =
          LagrangeHost.LoopHostCase.play(
            dir,
            %{
              "lagrange_egress_proxy" => proxy,
              "lagrange_loop_owner" => %{"name" => "dev1"},
              "lagrange_steward_create_account" => false,
              "lagrange_steward_file_owner" => user(),
              "lagrange_steward_unit_dir" => units,
              "lagrange_steward_etc" => Path.join(dir, "etc"),
              "lagrange_steward_checkout" => Path.join(dir, "steward/lagrange"),
              "lagrange_health_units_script" => script,
              "lagrange_health_trainq_script" => Path.join(dir, "bin/lagrange-health-trainq"),
              "lagrange_health_accounts" => ["dev1"],
              "lagrange_agent_share_accounts" => ["dev1"]
            },
            ["health.yml"],
            []
          )

        File.read!(Path.join(units, "lagrange-health.service"))
      end

      assert [_, logs] =
               Regex.run(
                 ~r/^Environment="LAGRANGE_UNIT_LOGS=([^"]*)"$/m,
                 health.(%{"port" => 7898})
               )

      assert "lagrange-egress-probe.service=/run/lagrange-egress-probe/status" in String.split(
               logs
             )

      plain = health.(%{})
      refute plain =~ "lagrange-egress-probe.service"

      for kind <- ["daily", "weekly"],
          do:
            assert(plain =~ "lagrange-review-#{kind}.service=/var/log/lagrange-review/review.log")

      assert plain =~ "--reviews /home/dev1/loops/_loop/reviews "

      assert File.read!(Path.join(@role, "templates/lagrange-egress-probe.service.j2")) =~
               "--out {{ lagrange_egress_probe_status }}"

      assert File.read!(Path.join(@role, "defaults/main.yml")) =~
               "lagrange_egress_probe_status: /run/lagrange-egress-probe/status\n"
    end
  end
end
