# protects: exactly one profile file attaches /usr/bin/bwrap on a loop host, and only a file no package owns is removed (deployment/FR-247/S1)
defmodule LagrangeHost.ApparmorForeignTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @tasks Path.join(LagrangeHost.package_roles(), "confinement/tasks/apparmor_foreign.yml")

  @platform "lagrange-loop-bwrap"
  @hand_made """
  # written by hand on 2026-11-07
  profile bwrap /usr/bin/bwrap flags=(unconfined) {
    userns,
    include if exists <local/bwrap>
  }
  """

  defp profiles(dir, files) do
    aa = Path.join(dir, "apparmor.d")
    File.mkdir_p!(aa)
    for {name, body} <- files, do: File.write!(Path.join(aa, to_string(name)), body)
    aa
  end

  # `dpkg -S` knows the files `owned.txt` lists, as `package: file`; `apparmor_parser` logs its arguments.
  defp stubs(dir, owned) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    File.write!(
      Path.join(dir, "owned.txt"),
      Enum.map_join(owned, "", fn {f, p} -> "#{f} #{p}\n" end)
    )

    File.write!(Path.join(dir, "parser.log"), "")

    File.write!(Path.join(bin, "dpkg"), """
    #!/bin/sh
    [ "$1" = "-S" ] || exit 2
    while read -r file package; do
      [ "$file" = "$2" ] && { echo "$package: $2"; exit 0; }
    done < "#{dir}/owned.txt"
    echo "dpkg-query: no path found matching pattern $2" >&2
    exit 1
    """)

    File.write!(Path.join(bin, "apparmor_parser"), """
    #!/bin/sh
    echo "$*" >> "#{dir}/parser.log"
    """)

    File.chmod!(Path.join(bin, "dpkg"), 0o755)
    File.chmod!(Path.join(bin, "apparmor_parser"), 0o755)
  end

  defp converge(dir, aa, vars, flags \\ []) do
    File.write!(Path.join(dir, "tasks.yml"), File.read!(@tasks))
    extra = Enum.map_join(vars[:extra] || %{}, fn {k, v} -> "    #{k}: #{JSON.encode!(v)}\n" end)

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      connection: local
      gather_facts: false
      vars:
        lagrange_product: lagrange-loop
        lagrange_aa_dir: #{aa}
        lagrange_aa_remove_foreign: #{vars[:remove] || false}
    #{extra}  tasks:
        - ansible.builtin.import_tasks: tasks.yml
    """)

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, play.yml) ++ flags,
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  defp changed(out) do
    [_, n] = Regex.run(~r/localhost\s+: ok=\d+\s+changed=(\d+)/, out)
    String.to_integer(n)
  end

  defp parser_log(dir),
    do: dir |> Path.join("parser.log") |> File.read!() |> String.split("\n", trim: true)

  defp platform(aa), do: Path.join(aa, @platform)

  defp platform_file,
    do: String.replace(@hand_made, "# written by hand on 2026-11-07", "# managed by the platform")

  describe "deployment/FR-247/S1" do
    @describetag scenario: "deployment/FR-247/S1"

    test "the hand-made bwrap profile goes, the platform file stays, and a second run changes nothing",
         %{tmp_dir: dir} do
      aa = profiles(dir, bwrap: @hand_made, "#{@platform}": platform_file())
      stubs(dir, [])

      {out, 0} = converge(dir, aa, remove: true)

      refute File.exists?(Path.join(aa, "bwrap"))
      assert File.exists?(platform(aa))
      assert changed(out) >= 1
      assert parser_log(dir) == ["-R #{aa}/bwrap", "-r -W #{platform(aa)}"]

      {out, 0} = converge(dir, aa, remove: true)

      assert changed(out) == 0
      assert length(parser_log(dir)) == 2
    end

    test "check mode reports the removal and leaves the file and the kernel alone", %{
      tmp_dir: dir
    } do
      aa = profiles(dir, bwrap: @hand_made, "#{@platform}": platform_file())
      stubs(dir, [])

      {out, 0} = converge(dir, aa, [remove: true], ["--check"])

      assert File.exists?(Path.join(aa, "bwrap"))
      assert changed(out) == 1
      assert parser_log(dir) == []
    end

    test "a profile file a package owns is refused naming the file and the package when removal is off",
         %{tmp_dir: dir} do
      aa =
        profiles(dir,
          "#{@platform}": platform_file(),
          "second-bwrap": "profile second /usr/bin/bwrap flags=(unconfined) { userns, }\n"
        )

      stubs(dir, [{Path.join(aa, "second-bwrap"), "apparmor-extra"}])

      {out, status} = converge(dir, aa, remove: false)

      refute status == 0
      assert File.exists?(Path.join(aa, "second-bwrap"))
      refute File.exists?(Path.join(aa, "disable"))
      assert out =~ Path.join(aa, "second-bwrap")
      assert out =~ "owned by package apparmor-extra"
    end

    test "a play that does not remove foreign files refuses the hand-made one, naming it",
         %{tmp_dir: dir} do
      aa = profiles(dir, bwrap: @hand_made, "#{@platform}": platform_file())
      stubs(dir, [])

      {out, status} = converge(dir, aa, remove: false)

      refute status == 0
      assert File.exists?(Path.join(aa, "bwrap"))
      assert out =~ Path.join(aa, "bwrap")
      assert out =~ "no package owns it"
    end

    test "the bare attach form is found too", %{tmp_dir: dir} do
      aa =
        profiles(dir,
          bare: "/usr/bin/bwrap flags=(unconfined) {\n  userns,\n}\n",
          "#{@platform}": platform_file(),
          unrelated: "profile other /usr/bin/other flags=(unconfined) { userns, }\n"
        )

      stubs(dir, [])

      {_out, 0} = converge(dir, aa, remove: true)

      refute File.exists?(Path.join(aa, "bare"))
      assert File.exists?(Path.join(aa, "unrelated"))
    end
  end

  describe "sandbox/FR-1564/S1" do
    @describetag scenario: "sandbox/FR-1564/S1"

    @userns_restrict "profile bwrap /usr/bin/bwrap flags=(unconfined) {\n  userns,\n}\n"

    test "a package's bwrap profile is disabled the Debian way, and a second run changes nothing",
         %{tmp_dir: dir} do
      aa =
        profiles(dir,
          "bwrap-userns-restrict": @userns_restrict,
          "#{@platform}": platform_file()
        )

      owned = Path.join(aa, "bwrap-userns-restrict")
      stubs(dir, [{owned, "apparmor"}])

      {out, 0} = converge(dir, aa, remove: true)

      assert File.exists?(owned), out
      assert File.read_link!(Path.join(aa, "disable/bwrap-userns-restrict")) == owned
      assert parser_log(dir) == ["-R #{owned}", "-r -W #{platform(aa)}"]

      {out, 0} = converge(dir, aa, remove: true)

      assert changed(out) == 0, out
      assert length(parser_log(dir)) == 2
    end

    test "check mode reports the disable and leaves the kernel alone", %{tmp_dir: dir} do
      aa =
        profiles(dir, "bwrap-userns-restrict": @userns_restrict, "#{@platform}": platform_file())

      stubs(dir, [{Path.join(aa, "bwrap-userns-restrict"), "apparmor"}])

      {out, 0} = converge(dir, aa, [remove: true], ["--check"])

      assert changed(out) >= 1, out
      assert parser_log(dir) == []
    end
  end

  describe "deployment/FR-296/S3" do
    @describetag scenario: "deployment/FR-296/S3"
    @describetag subject: "deployment/FR-296/S3"

    @loop_tasks Path.join(LagrangeHost.package_roles(), "loop_host/tasks/main.yml")

    # The AppArmor variables the loop play's inclusion of the profile tasks sets.
    defp loop_aa_vars do
      @loop_tasks
      |> YamlElixir.read_from_file!()
      |> Enum.find(
        &(get_in(&1, ["ansible.builtin.include_role", "tasks_from"]) == "apparmor_profiles")
      )
      |> Map.fetch!("vars")
      |> Map.filter(fn {name, _} -> String.starts_with?(name, "lagrange_aa_") end)
    end

    test "the loop play keeps only its own bwrap profile, removing a listed tenant's",
         %{tmp_dir: dir} do
      aa =
        profiles(dir,
          "#{@platform}": platform_file(),
          "demo-bwrap": String.replace(platform_file(), "platform", "demo tenant"),
          "other-bwrap": "profile other /usr/bin/bwrap flags=(unconfined) { userns, }\n"
        )

      stubs(dir, [])
      extra = Map.put(loop_aa_vars(), "lagrange_tenants", [%{"name" => "demo", "index" => 0}])

      {out, 0} = converge(dir, aa, remove: true, extra: extra)

      assert File.exists?(platform(aa)), out
      refute File.exists?(Path.join(aa, "demo-bwrap")), out
      refute File.exists?(Path.join(aa, "other-bwrap")), out
    end
  end

  describe "deployment/FR-296/S4" do
    @describetag scenario: "deployment/FR-296/S4"
    @describetag subject: "deployment/FR-296/S4"

    # The host play's AppArmor tasks for product `demo`, in check mode, on a host in `groups`.
    defp host_play(dir, aa, groups) do
      File.write!(
        Path.join(dir, "hosts.ini"),
        Enum.map_join(groups, "", &"[#{&1}]\nlocalhost ansible_connection=local\n")
      )

      File.write!(Path.join(dir, "host.yml"), """
      - hosts: localhost
        gather_facts: false
        vars:
          lagrange_product: demo
          lagrange_host_tenant: false
          lagrange_kernel_apply: false
          lagrange_aa_dir: #{aa}
        tasks:
          - ansible.builtin.include_role:
              name: confinement
              tasks_from: apparmor_profiles
      """)

      [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

      LagrangeHost.LocalPlay.cmd(
        ~w(--from ansible-core==#{core} ansible-playbook -i hosts.ini host.yml --check),
        cd: dir,
        stderr_to_stdout: true,
        env: [
          {"ANSIBLE_NOCOLOR", "1"},
          {"PYTHONDONTWRITEBYTECODE", "1"},
          {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
          {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
        ]
      )
    end

    defp written(out) do
      [_, task] = String.split(out, "TASK [confinement : The AppArmor profiles]")
      [task | _] = String.split(task, "TASK [")
      Regex.scan(~r/changed: \[localhost\] => \(item=([\w-]+)\)/, task) |> Enum.map(&List.last/1)
    end

    test "on a loop host the host play writes no bwrap profile of its own and keeps the loop's",
         %{tmp_dir: dir} do
      aa =
        profiles(dir,
          "#{@platform}": platform_file(),
          "demo-bwrap": String.replace(platform_file(), "platform", "demo tenant")
        )

      stubs(dir, [])

      {out, status} = host_play(dir, aa, ~w(loop platform))

      assert status == 0, out
      assert written(out) == ["demo-unshare"], out
      assert File.exists?(platform(aa)), out
    end

    test "on a host outside the loop group the host play still writes its bwrap profile",
         %{tmp_dir: dir} do
      aa = profiles(dir, [])
      stubs(dir, [])

      {out, status} = host_play(dir, aa, ~w(platform))

      assert status == 0, out
      assert written(out) == ["demo-bwrap", "demo-unshare"], out
    end
  end
end
