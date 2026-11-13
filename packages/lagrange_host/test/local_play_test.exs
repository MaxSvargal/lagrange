defmodule LagrangeHost.LocalPlayTest do
  @moduledoc """
  A test that runs a play against its own machine runs it as the developer,
  on the real host. `LocalPlay` is the one door, and it stays shut to
  escalation and to a working directory that is not scratch.
  """
  # protects: a local play never escalates to root on the machine that runs the suite, and never runs on a host the loop_host role converged (deployment/FR-304/S1, S2)
  use ExUnit.Case, async: false

  @moduletag :local_play

  alias LagrangeHost.LocalPlay

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  describe "local?/1" do
    test "names an Ansible run whatever the connection, since the inventory may be a file" do
      assert LocalPlay.local?([
               "--from",
               "x",
               "ansible-playbook",
               "-i",
               "localhost,",
               "-c",
               "local",
               "play.yml"
             ])

      assert LocalPlay.local?(~w(--from x ansible-playbook --connection=local site.yml))
      assert LocalPlay.local?(~w(--from x ansible localhost -m debug))
    end

    test "names a run whose inventory is a file, which the arguments do not show" do
      assert LocalPlay.local?(~w(--from x ansible-playbook -i hosts.ini play.yml))
    end

    test "leaves a tool install alone" do
      refute LocalPlay.local?(~w(--from x ansible-galaxy collection install a.b))
    end
  end

  describe "guard/1" do
    test "refuses a working directory that is not scratch" do
      assert_raise ArgumentError, ~r/scratch/, fn -> LocalPlay.guard(cd: System.user_home!()) end
      assert_raise ArgumentError, ~r/scratch/, fn -> LocalPlay.guard(cd: File.cwd!()) end
      assert_raise ArgumentError, ~r/needs :cd/, fn -> LocalPlay.guard([]) end
    end

    test "turns escalation off and keeps the caller's environment", %{tmp_dir: dir} do
      env = LocalPlay.guard(cd: dir, env: [{"A", "1"}, {"ANSIBLE_SUDO_EXE", "sudo"}])[:env]

      assert {"A", "1"} in env
      assert {"ANSIBLE_SUDO_EXE", "false"} in env
      refute {"ANSIBLE_SUDO_EXE", "sudo"} in env
      assert {"LAGRANGE_LOCAL_PLAY", "1"} in env
    end
  end

  test "a task that asks for root fails instead of running as root", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "play.yml"), """
    - hosts: localhost
      gather_facts: false
      tasks:
        - ansible.builtin.command: touch #{dir}/escalated
          become: true
    """)

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    {out, status} =
      LocalPlay.cmd(
        ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml),
        cd: dir,
        stderr_to_stdout: true,
        env: [{"ANSIBLE_NOCOLOR", "1"}]
      )

    assert status != 0 and out =~ "FAILED", out
    refute File.exists?(Path.join(dir, "escalated"))
  end

  describe "the converged marker" do
    setup %{tmp_dir: dir} do
      before = Application.fetch_env(:lagrange_host, :converged_marker)

      on_exit(fn ->
        case before do
          {:ok, path} -> Application.put_env(:lagrange_host, :converged_marker, path)
          :error -> Application.delete_env(:lagrange_host, :converged_marker)
        end
      end)

      stub = Path.join(dir, "ansible-playbook")
      File.write!(stub, "#!/bin/sh\necho ran >> #{Path.join(dir, "calls")}\n")
      File.chmod!(stub, 0o755)
      %{stub: stub, calls: Path.join(dir, "calls"), marker: Path.join(dir, "host-converged")}
    end

    @tag scenario: "deployment/FR-304/S1"
    test "a converged host refuses a local play, naming the marker, and never calls ansible-playbook",
         %{tmp_dir: dir, stub: stub, calls: calls, marker: marker} do
      File.write!(marker, "")
      Application.put_env(:lagrange_host, :converged_marker, marker)

      assert {:error, reason} =
               LocalPlay.run(stub, ["-i", "localhost,", "-c", "local", "play.yml"], cd: dir)

      assert reason =~ marker
      refute File.exists?(calls)
    end

    @tag scenario: "deployment/FR-304/S2"
    test "a scratch host without the marker runs the play once",
         %{tmp_dir: dir, stub: stub, calls: calls, marker: marker} do
      Application.put_env(:lagrange_host, :converged_marker, marker)

      assert {_, 0} =
               LocalPlay.run(stub, ["-i", "localhost,", "-c", "local", "play.yml"], cd: dir)

      assert File.read!(calls) == "ran\n"
    end
  end
end
