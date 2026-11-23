# protects: a loop host installs the versions the declaring repository's mise.toml pins, read by Ansible itself, and a line the reader cannot read is refused before the playbook runs (deployment/FR-248/S2, S3)
defmodule LagrangeHost.HostLoopPinsTest do
  use ExUnit.Case, async: false

  @moduletag :local_play

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fixtures Path.expand("fixtures", __DIR__)
  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  defp repo(root, mise) do
    File.cp_r!(Path.join(@fixtures, "loop_host"), root)
    File.write!(Path.join(root, "mise.toml"), mise)
    root
  end

  defp derive(root),
    do:
      LagrangeHost.Playbook.derive(LagrangeHost.load(root), root, [], [
        LagrangeHost.package_roles()
      ])

  # The map Ansible resolves `lagrange_toolchain_pins` to from the derived variables file.
  defp resolved(root) do
    dir = Path.join(root, "play")
    File.mkdir_p!(dir)
    vars = Path.join(dir, "extensions.yml")
    File.write!(vars, derive(root)["group_vars/all/extensions.yml"])

    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      connection: local
      gather_facts: false
      tasks:
        - ansible.builtin.copy:
            content: '{"pins": {{ lagrange_toolchain_pins | to_json }}, "tools": {{ lagrange_toolchain_tools | to_json }}}'
            dest: out.json
    """)

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    {out, status} =
      LagrangeHost.LocalPlay.cmd(
        ~w(--from ansible-core==#{core} ansible-playbook -i localhost, play.yml
           -e @#{vars} -e) ++ ["lagrange_repo_root=#{root}"],
        cd: dir,
        stderr_to_stdout: true,
        env: [{"ANSIBLE_NOCOLOR", "1"}, {"PYTHONDONTWRITEBYTECODE", "1"}]
      )

    assert status == 0, out
    dir |> Path.join("out.json") |> File.read!() |> JSON.decode!()
  end

  describe "deployment/FR-248/S2" do
    @describetag scenario: "deployment/FR-248/S2"

    test "the pins are the lines of mise.toml, and editing the file changes them with no other edit",
         %{tmp_dir: root} do
      repo(root, """
      # The toolchain.
      [tools]
      erlang = "29.1.2"
      node = "22.23.4"
      uv = "0.10.9"
      "npm:@fission-ai/openspec" = "1.11.0"

      [env]
      KERL_BUILD_DOCS = "no"
      """)

      before = derive(root)
      first = resolved(root)

      assert first["pins"] == %{
               "erlang" => "29.1.2",
               "node" => "22.23.4",
               "uv" => "0.10.9",
               "npm:@fission-ai/openspec" => "1.11.0"
             }

      assert first["tools"] == ~w(erlang node uv npm:@fission-ai/openspec)

      File.write!(Path.join(root, "mise.toml"), """
      [tools]
      erlang = "29.1.2"
      uv = "0.11.0"
      """)

      assert derive(root) == before
      assert resolved(root)["pins"] == %{"erlang" => "29.1.2", "uv" => "0.11.0"}
    end
  end

  describe "deployment/FR-248/S3" do
    @describetag scenario: "deployment/FR-248/S3"

    @unreadable """
    [tools]
    erlang = "29.1.2"
    elixir = "1.20.4-otp-29"
    node = { version = "22" }
    """

    test "a line the reader cannot read is refused naming the file, the line number and the line",
         %{tmp_dir: root} do
      repo(root, @unreadable)

      error = assert_raise ArgumentError, fn -> derive(root) end
      assert error.message =~ Path.join(root, "mise.toml")
      assert error.message =~ "line 4"
      assert error.message =~ ~s|node = { version = "22" }|
    end

    test "host.converge refuses it before it runs ansible-playbook", %{tmp_dir: root} do
      repo(root, @unreadable)
      test = self()

      runner = fn exe, args, _opts ->
        send(test, {:ran, exe, args})
        {"", 0}
      end

      capture_io(:stderr, fn ->
        error =
          assert_raise Mix.Error, fn ->
            File.cd!(root, fn ->
              Mix.Tasks.Host.Converge.run(["--dry-run"],
                tools: fn _, _ -> :ok end,
                runner: runner,
                dirs: [LagrangeHost.package_roles()]
              )
            end)
          end

        assert error.message =~ "line 4"
      end)

      refute_received {:ran, _exe, _args}
    end

    test "a comment, a blank line and another table are not tool lines", %{tmp_dir: root} do
      repo(root, """
      # [tools] in a comment

      [settings]
      experimental = true

      [tools]
      # pinned
      erlang = "29.1.2"

      [env]
      WEIRD = { a = 1 }
      """)

      assert {:ok, [{"erlang", "29.1.2"}]} = LagrangeHost.LoopPins.read(root)
    end

    test "a file with no tools is refused", %{tmp_dir: root} do
      repo(root, "[settings]\nexperimental = true\n")
      error = assert_raise ArgumentError, fn -> derive(root) end
      assert error.message =~ "no tool under [tools]"
    end
  end
end
