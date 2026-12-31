defmodule Lagrange.Loop.SpawnTest do
  @moduledoc "Every child the loop starts goes through one helper (`coding-loop/FR-10330`, `coding-loop/FR-10390`)."
  # protects: coding-loop/FR-10330, coding-loop/FR-10390
  # guards: real child processes with grandchildren under a poisoned parent env, and a source scan; the scan is the only way to see a new call site.
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO, only: [capture_io: 1]
  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Loop.Spawn

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @poison %{
    "MIX_BUILD_ROOT" => "/sentinel/build-root",
    "MIX_BUILD_PATH" => "/sentinel/build-path",
    "MIX_DEPS_PATH" => "/sentinel/deps",
    "MIX_OS_CONCURRENCY_LOCK" => "0",
    "LAGRANGE_PATH" => "/sentinel/lagrange",
    "GIT_DIR" => "/sentinel/git-dir",
    "GIT_WORK_TREE" => "/sentinel/work-tree",
    "GIT_INDEX_FILE" => "/sentinel/index"
  }

  defp poison!, do: with_env(@poison)

  defp alive?(pid), do: match?({_, 0}, System.cmd("kill", ["-0", pid], stderr_to_stdout: true))

  defp gone_within?(pid, ms) do
    Enum.any?(1..div(ms, 100), fn _ ->
      Process.sleep(100)
      not alive?(pid)
    end)
  end

  defp waiting?(mark) do
    {out, 0} = System.cmd("ps", ["-ax", "-o", "command="])
    out =~ mark
  end

  defp none_within?(mark, ms) do
    Enum.any?(1..div(ms, 100), fn _ ->
      Process.sleep(100)
      not waiting?(mark)
    end)
  end

  test "no deadline timer outlives a command that ends at once" do
    for _ <- 1..100, do: assert({_, 0} = Spawn.cmd("true", [], deadline: 86_400_419))

    assert none_within?("86400.419", 3_000)
  end

  test "the waiting processes end when the process that started them is killed" do
    port = Spawn.open("sleep", ["29.3"], deadline: 86_400_417, port: [:exit_status])
    {:os_pid, wrapper} = Port.info(port, :os_pid)
    Process.sleep(300)
    assert waiting?("86400.417")

    {_, 0} = System.cmd("kill", ["-KILL", Integer.to_string(wrapper)])
    Port.close(port)

    assert none_within?("86400.417", 10_000)
  end

  @tag scenario: "coding-loop/FR-10330/S1"
  test "env/1 unsets the runtime and git variables the caller does not name" do
    env = Spawn.env([{"MIX_DEPS_PATH", "/slot/deps"}, {"MIX_ENV", "test"}])

    assert {"MIX_DEPS_PATH", "/slot/deps"} in env
    refute {"MIX_DEPS_PATH", nil} in env

    for name <-
          ~w(MIX_BUILD_ROOT MIX_BUILD_PATH MIX_LOCKFILE MIX_OS_CONCURRENCY_LOCK LAGRANGE_PATH GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE),
        do: assert({name, nil} in env)
  end

  @tag scenario: "coding-loop/FR-10390/S1"
  test "a child sees no variable of the poisoned parent unless the caller names or inherits it" do
    poison!()

    {out, 0} =
      Spawn.cmd("env", [],
        env: [{"MIX_DEPS_PATH", "/slot/deps"}],
        inherit: ["LAGRANGE_PATH"],
        deadline: 10_000
      )

    seen =
      out
      |> String.split("\n", trim: true)
      |> Map.new(&List.to_tuple(String.split(&1, "=", parts: 2)))

    assert seen["MIX_DEPS_PATH"] == "/slot/deps"
    assert seen["LAGRANGE_PATH"] == "/sentinel/lagrange"

    assert Map.take(
             seen,
             ~w(MIX_BUILD_ROOT MIX_BUILD_PATH MIX_OS_CONCURRENCY_LOCK GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE)
           ) ==
             %{}
  end

  @tag scenario: "coding-loop/FR-10390/S2"
  test "the deadline kills the child's whole process group and says 124", %{tmp_dir: dir} do
    pids = Path.join(dir, "pids")
    script = ~s(sleep 60 & echo $! > "#{pids}"; sleep 60)

    started = System.monotonic_time(:millisecond)
    assert {_, 124} = Spawn.cmd("sh", ["-c", script], deadline: 500)
    assert System.monotonic_time(:millisecond) - started < 5_000

    grandchild = pids |> File.read!() |> String.trim()
    assert gone_within?(grandchild, 6_000)
  end

  @tag scenario: "coding-loop/FR-10390/S3"
  test "the caller's exit kills the child's whole process group", %{tmp_dir: dir} do
    pids = Path.join(dir, "pids")
    script = ~s(sleep 60 & echo $! > "#{pids}"; sleep 60)

    caller = spawn(fn -> Spawn.cmd("sh", ["-c", script], deadline: 60_000) end)
    Enum.find(1..50, fn _ -> Process.sleep(100) == :ok and File.exists?(pids) end)
    Process.exit(caller, :kill)

    grandchild = pids |> File.read!() |> String.trim()
    assert gone_within?(grandchild, 8_000)
  end

  test "output beyond the cap is dropped and the child still ends" do
    assert {out, 0} =
             Spawn.cmd("sh", ["-c", "yes | head -c 100000"], deadline: 10_000, max_output: 1_000)

    assert byte_size(out) < 1_100
    assert out =~ "[output capped]"
  end

  test "a text stream gets whole characters where the port cuts one, and an invalid byte replaced" do
    script = "printf 'a\\320'; sleep 0.3; printf '\\277\\377b\\320'"

    out =
      capture_io(fn ->
        assert {_, 0} =
                 Spawn.cmd("bash", ["-c", script],
                   deadline: 10_000,
                   into: IO.stream(:stdio, :line)
                 )
      end)

    assert out == "a\u043F\uFFFDb\uFFFD"
  end

  test "a missing deadline refuses before anything starts" do
    assert_raise KeyError, fn -> Spawn.cmd("true", [], []) end
  end

  @exempt Path.expand("spawn_exempt.txt", __DIR__)
  @spawn ~r/System\.cmd\(|System\.shell\(|Port\.open\(|:os\.cmd\(|:erlang\.open_port\(|MuonTrap\./

  @tag scenario: ["coding-loop/FR-10390/S4", "coding-loop/FR-10330/S2"]
  test "no child process in lib starts outside Spawn" do
    lib = Path.expand("../../../lib", __DIR__)
    exempt = @exempt |> File.read!() |> String.split("\n", trim: true)

    offenders =
      for file <- Path.wildcard(Path.join(lib, "**/*.ex")),
          rel = Path.relative_to(file, lib),
          rel != "lagrange/loop/spawn.ex",
          {line, n} <- file |> File.read!() |> String.split("\n") |> Enum.with_index(1),
          line =~ @spawn,
          "#{rel}:#{String.trim(line)}" not in exempt,
          do: "#{rel}:#{n}"

    assert offenders == []
  end
end
