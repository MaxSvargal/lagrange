# protects: the access role's fail2ban jail never bans loopback, the fleet's hosts or the operator's addresses (deployment/FR-2023/S1)
# protects: the hardening drop-in's AllowUsers lets in every account the roles manage and every lagrange_ssh_extra_users entry, passes sshd -t, refuses a converge that would lock out an account holding a key, and prints its change first (deployment/FR-2024/S1 to S4)
defmodule LagrangeHost.AccessSshGuardTest do
  use ExUnit.Case, async: true

  alias LagrangeHost.Fleet

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @templates Path.join(LagrangeHost.package_roles(), "access/templates")
  @sshd "/usr/sbin/sshd"

  @loop %{
    "ansible_user" => "dev1",
    "lagrange_loop_owner" => %{"name" => "loop"},
    "lagrange_loop_operator" => "loopops",
    "lagrange_loop_claude_accounts" => [%{"name" => "pool", "user" => "claude3"}],
    "lagrange_ssh_extra_users" => ["dev2", "vetin", "root"]
  }

  defp play(dir, vars, tasks) do
    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([%{hosts: "localhost", gather_facts: false, vars: vars, tasks: tasks}])
    )

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml),
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
        {"LAGRANGE_REPO_ROOT", dir}
      ]
    )
  end

  defp dropin(dir), do: Path.join(dir, "sshd_config.d/00-lagrange-loop-hardening.conf")

  defp harden(dir, vars) do
    File.mkdir_p!(Path.join(dir, "home"))
    File.mkdir_p!(Path.dirname(dropin(dir)))

    play(
      dir,
      Map.merge(vars, %{
        "lagrange_sshd_dropin" => dropin(dir),
        "lagrange_ssh_home_root" => Path.join(dir, "home")
      }),
      [
        %{
          "ansible.builtin.include_role" => %{
            "name" => "access",
            "tasks_from" => "allow_users.yml",
            "public" => true
          }
        },
        %{
          "ansible.builtin.template" => %{
            "src" => Path.join(@templates, "00-product-hardening.conf.j2"),
            "dest" => dropin(dir),
            "mode" => "0644"
          }
        }
      ]
    )
  end

  defp key(dir, account) do
    path = Path.join(dir, "home/#{account}/.ssh/authorized_keys")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "ssh-ed25519 AAAA #{account}\n")
  end

  defp host_key(dir) do
    path = Path.join(dir, "host_key")

    if not File.exists?(path) do
      {_, 0} =
        System.cmd("ssh-keygen", ~w(-q -t ed25519 -N) ++ ["", "-f", path], stderr_to_stdout: true)
    end

    path
  end

  defp allowed(dir, user) do
    {out, 0} =
      System.cmd(@sshd, [
        "-T",
        "-f",
        dropin(dir),
        "-h",
        host_key(dir),
        "-C",
        "user=#{user},host=h,addr=192.0.2.1"
      ])

    for "allowusers " <> name <- String.split(out, "\n"), do: name
  end

  describe "deployment/FR-2024/S1" do
    @describetag scenario: "deployment/FR-2024/S1"

    test "every managed account and extra user is allowed, root is not, and sshd -t passes",
         %{tmp_dir: dir} do
      key(dir, "dev2")
      {out, 0} = harden(dir, @loop)

      {check, code} =
        System.cmd(@sshd, ["-t", "-f", dropin(dir), "-h", host_key(dir)], stderr_to_stdout: true)

      assert code == 0, check

      assert Enum.sort(allowed(dir, "dev1")) ==
               Enum.sort(~w(dev1 loop loopops claude3 dev2 vetin)),
             out

      assert File.read!(dropin(dir)) =~ "PermitRootLogin no"
    end
  end

  describe "deployment/FR-2024/S2" do
    @describetag scenario: "deployment/FR-2024/S2"

    test "an account holding a key that AllowUsers leaves out stops the converge before the drop-in changes",
         %{tmp_dir: dir} do
      File.mkdir_p!(Path.dirname(dropin(dir)))
      File.write!(dropin(dir), "PermitRootLogin no\n")
      key(dir, "dev2")
      key(dir, "eve")

      {out, code} = harden(dir, @loop)

      assert code != 0
      assert out =~ "would lock out eve", out
      assert out =~ "lagrange_ssh_extra_users", out
      assert File.read!(dropin(dir)) == "PermitRootLogin no\n"
    end
  end

  describe "deployment/FR-2024/S3" do
    @describetag scenario: "deployment/FR-2024/S3"

    test "the converge prints what AllowUsers gains and loses, then unchanged on a second run",
         %{tmp_dir: dir} do
      File.mkdir_p!(Path.dirname(dropin(dir)))
      File.write!(dropin(dir), "PermitRootLogin no\nAllowUsers loop olduser\n")

      {out, 0} = harden(dir, @loop)

      assert out =~ ~r/AllowUsers: adds dev1 loopops claude3 dev2 vetin; removes olduser/, out

      {out, 0} = harden(dir, @loop)
      assert out =~ "AllowUsers: unchanged", out
    end
  end

  describe "deployment/FR-2024/S4" do
    @describetag scenario: "deployment/FR-2024/S4"

    test "a host that is no loop host and names no extra user gets no AllowUsers line",
         %{tmp_dir: dir} do
      key(dir, "someone")
      {out, 0} = harden(dir, %{"ansible_user" => "admin"})

      refute File.read!(dropin(dir)) =~ "AllowUsers", out
    end
  end

  describe "deployment/FR-2023/S1" do
    @describetag scenario: "deployment/FR-2023/S1"

    test "the sshd jail bans after three failures a day and never bans loopback, the fleet or the operator",
         %{tmp_dir: dir} do
      hosts =
        for {name, ssh, role} <- [
              {"dev", "dev1@130.17.17.61", :loop},
              {"check", "gate@178.172.172.255", :check},
              {"spare", "loop@217.194.148.240", :loop}
            ],
            do: %{name: name, ssh: ssh, role: role, products: ["lagrange"]}

      path = Path.join(dir, "fleet.exs")
      File.write!(path, inspect(%{hosts: hosts}, limit: :infinity))
      {:ok, fleet} = Fleet.read(path)
      {:ok, derived} = Fleet.derive(fleet, "dev")
      jail = Path.join(dir, "lagrange-sshd.local")

      {out, 0} =
        play(
          dir,
          %{
            "lagrange_fleet" => Map.new(derived, fn {k, v} -> {to_string(k), v} end),
            "lagrange_ssh_guard_allow" => ["198.51.100.7"]
          },
          [
            %{
              "ansible.builtin.template" => %{
                "src" => Path.join(@templates, "lagrange-sshd.local.j2"),
                "dest" => jail,
                "mode" => "0644"
              }
            }
          ]
        )

      text = File.read!(jail)
      [ignore] = Regex.run(~r/^ignoreip = (.*)$/m, text, capture: :all_but_first)

      assert String.split(ignore) ==
               ~w(127.0.0.1/8 ::1 130.17.17.61 178.172.172.255 217.194.148.240 198.51.100.7),
             text <> out

      assert text =~ ~r/^\[sshd\]\nenabled = true$/m
      assert text =~ ~r/^maxretry = 3$/m
      assert text =~ ~r/^findtime = 1d$/m
      assert text =~ ~r/^bantime.increment = true$/m
    end
  end
end
