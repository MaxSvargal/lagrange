defmodule Lagrange.Loop.PoolReapTest do
  # protects: coding-loop/FR-475 stopping a loop unit ends every process its
  # turns started as a pool user, and no other process of that user, through
  # the helper a turn already runs under; a refused reap never fails the stop.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{HostProfile, PoolReap}
  alias Lagrange.Loop.Agent.Cli

  @run "aaaa1111"
  @other "bbbb2222"
  @carried "cccc3333"

  defp profile!(dir, accounts) do
    path = Path.join(dir, "loop_host.exs")
    File.write!(path, inspect(root: Path.join(dir, "host_root"), accounts: accounts))
    {:ok, profile} = HostProfile.load(dir, %{"LAGRANGE_LOOP_HOST" => path})
    profile
  end

  # `sudo -n HELPER USER sh -c SCRIPT sh RUN`, run here as the test's own user.
  defp sudo!(dir, status \\ 0) do
    path = Path.join(dir, "sudo")

    File.write!(path, """
    #!/bin/sh
    echo "$3" >> "#{dir}/reaped"
    [ #{status} -eq 0 ] || { echo refused >&2; exit #{status}; }
    shift 3
    exec "$@"
    """)

    File.chmod!(path, 0o755)
    path
  end

  # A BEAM and the `erl_child_setup` it starts, both carrying `tag` in their environment.
  # `ps` hides the environment of Apple's own binaries (`sh`, `sleep`), so a stand-in that
  # is none of them keeps the test the same on every machine.
  defp start!(tag) do
    port =
      Port.open({:spawn_executable, System.find_executable("erl")}, [
        :exit_status,
        args: ["-noshell", "-eval", "timer:sleep(300000)."],
        env: [{~c"LAGRANGE_LOOP_RUN", String.to_charlist(tag)}]
      ])

    {:os_pid, os_pid} = Port.info(port, :os_pid)
    wait_children(os_pid, 100)
    os_pid
  end

  defp wait_children(pid, 0), do: flunk("no child of #{pid}")

  defp wait_children(pid, tries) do
    if children(pid) == [], do: Process.sleep(100) && wait_children(pid, tries - 1)
  end

  defp alive?(pid),
    do: match?({_, 0}, System.cmd("kill", ["-0", "#{pid}"], stderr_to_stdout: true))

  defp gone?(pid, tries \\ 40) do
    cond do
      not alive?(pid) -> true
      tries == 0 -> false
      true -> Process.sleep(100) && gone?(pid, tries - 1)
    end
  end

  defp children(pid) do
    {out, _} = System.cmd("pgrep", ["-P", "#{pid}", "-f", "erl_child_setup"])
    out |> String.split("\n", trim: true) |> Enum.map(&String.to_integer/1)
  end

  setup %{dir: dir} do
    {:ok, profile: profile!(dir, [[name: "own"], [name: "dev2", user: "dev2"]])}
  end

  @tag scenario: "coding-loop/FR-475/S1"
  @tag subject: "coding-loop/FR-475/S1/the-tag-of-a-turn"
  test "a reap ends the tagged shell and its child", %{dir: dir, profile: profile} do
    pid = start!(@run)
    [child | _] = children(pid)
    on_exit(fn -> System.cmd("kill", ["-9", "#{pid}", "#{child}"], stderr_to_stdout: true) end)

    assert [{"dev2", :ok}] = PoolReap.run(profile, @run, sudo: sudo!(dir), grace: 2)

    assert gone?(pid)
    assert gone?(child)
    assert File.read!(Path.join(dir, "reaped")) == "dev2\n"
  end

  @tag scenario: "coding-loop/FR-475/S1"
  @tag subject: "coding-loop/FR-475/S1/the-reap"
  test "a turn as a pool user carries the loop's tag", %{dir: dir} do
    seen = Path.join(dir, "seen")
    work = Path.join(dir, "work") |> tap(&File.mkdir_p!/1)

    cli = Path.join(dir, "claude")

    File.write!(cli, """
    #!/bin/sh
    echo "${LAGRANGE_LOOP_RUN:-none}" >> "#{seen}"
    echo '{"type":"result","session_id":"s1","result":"done","structured_output":{}}'
    """)

    File.chmod!(cli, 0o755)
    request = %{prompt: "p", system: "s", settings: "{}", cwd: work, model: [model: "haiku"]}

    request =
      Map.merge(request, %{resume: nil, schema: %{}, env: [], on_call: fn _, _ -> :cont end})

    assert {:ok, _} =
             Cli.turn(Map.put(request, :as, "dev2"),
               executable: cli,
               sudo: sudo!(dir),
               run: @carried
             )

    assert File.read!(seen) == @carried <> "\n"
  end

  @tag scenario: "coding-loop/FR-475/S2"
  test "another loop's process of the same user stays", %{dir: dir, profile: profile} do
    mine = start!(@run)
    theirs = start!(@other)
    [their_child | _] = children(theirs)

    on_exit(fn ->
      System.cmd("kill", ["-9", "#{theirs}", "#{their_child}", "#{mine}"], stderr_to_stdout: true)
    end)

    PoolReap.run(profile, @run, sudo: sudo!(dir), grace: 2)

    assert gone?(mine)
    assert alive?(theirs)
    assert alive?(their_child)
  end

  @tag scenario: "coding-loop/FR-475/S3"
  test "a refused reap returns the user and its status and raises nothing", %{
    dir: dir,
    profile: profile
  } do
    assert [{"dev2", {:error, {1, _}}}] =
             PoolReap.run(profile, @run, sudo: sudo!(dir, 1), grace: 1)
  end

  test "a profile with no pool user reaps nothing", %{dir: dir} do
    profile = profile!(dir, [[name: "own"]])
    assert [] = PoolReap.run(profile, @run, sudo: sudo!(dir), grace: 1)
    refute File.exists?(Path.join(dir, "reaped"))
  end
end
