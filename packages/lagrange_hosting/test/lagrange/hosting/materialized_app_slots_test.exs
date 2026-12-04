defmodule Lagrange.Hosting.MaterializedAppSlotsTest do
  @moduledoc """
  Starting and stopping one slot of a published application.

  The stop scripts run under a real `sh` against real processes that carry
  each slot's marker. Every slot name here is unique to its test, so another
  run's `pkill -f` matches none of this run's decoys (`testing/FR-048`).
  """
  use ExUnit.Case, async: true
  # guards: unstated -- stopping one published slot leaves the other slot and the root running

  alias Lagrange.Hosting.Schema
  alias Lagrange.Hosting.MaterializedApp

  describe "stop/2 stops one slot and not its neighbour" do
    @tag subject: "Lagrange.Hosting.Schema/stopping-b-leaves-root-running"
    test "stopping b leaves a and the root running" do
      lane = lane()
      a = decoy("lagrange-slot=#{lane}-a")
      b = decoy("lagrange-slot=#{lane}-b")
      root = decoy("mix phx.server #{lane}")

      assert {_, 0} = System.cmd("sh", ["-c", MaterializedApp.stop_script("#{lane}-b")])

      refute alive?(b)
      assert alive?(a)
      assert alive?(root)
    end

    # ⚠️ Matched with `pgrep`, never run: the root's pattern is `[p]hx.server`,
    # and running it here kills the developer's own server.
    @tag subject: "Lagrange.Hosting.Schema/stopping-root-matches-root-neither-slot"
    test "stopping the root matches the root and neither slot" do
      lane = lane()
      a = decoy("lagrange-slot=#{lane}-a")
      b = decoy("lagrange-slot=#{lane}-b")
      root = decoy("mix phx.server #{lane}")

      [_, pattern] = Regex.run(~r/pkill -f '([^']+)'/, MaterializedApp.stop_script(:root))
      {out, _} = System.cmd("pgrep", ["-f", pattern])
      matched = String.split(out)

      assert "#{root}" in matched
      refute "#{a}" in matched
      refute "#{b}" in matched
    end

    @tag subject: "Lagrange.Hosting.Schema/stopping-slot-nothing-running-succeeds"
    test "stopping a slot with nothing running succeeds" do
      assert {_, 0} = System.cmd("sh", ["-c", MaterializedApp.stop_script("#{lane()}-z")])
    end

    @tag subject: "Lagrange.Hosting.Schema/stop-script-quotes-exactly-slot-marker"
    test "the stop script quotes exactly the slot's marker" do
      lane = lane()
      script = MaterializedApp.stop_script("#{lane}-b")
      [first | rest] = String.graphemes("#{lane}-b")
      marker = "(lagrange|axonn)-slot=[#{first}]#{Enum.join(rest)}"

      assert Regex.scan(~r/p(?:kill|grep)(?: -9)? -f '([^']+)'/, script, capture: :all_but_first) ==
               [[marker], [marker], [marker]]

      assert MaterializedApp.stop_script("b") =~ "pkill -f '(lagrange|axonn)-slot=[b]'"
    end
  end

  describe "start/2's script serves the slot on its own port" do
    @tag subject: "Lagrange.Hosting.Schema/runs-slot-port-marker-sourcing-root-s"
    test "runs from the slot, on PORT, with the marker, sourcing the root's env" do
      script = MaterializedApp.slot_script("b", 4001)

      assert script =~ "cd /workspace/.slots/b || exit 64"
      assert script =~ "export PORT=4001"
      assert script =~ "lagrange-slot=b"
      assert script =~ ". /workspace/"
      refute script =~ "phx.server"
      refute script =~ "/workspace/.slots/b/."
    end

    @tag subject: "Lagrange.Hosting.Schema/each-slot-writes-own-log-apart-root"
    test "each slot writes its own log, apart from the root's" do
      logs = Enum.map([:root, "a", "b"], &MaterializedApp.log_path/1)

      assert Enum.uniq(logs) == logs
      assert MaterializedApp.log_path(:root) == MaterializedApp.log_path()
      assert MaterializedApp.slot_script("a", 4000) =~ "log=#{MaterializedApp.log_path("a")}"
    end

    # ⚠️ Copied first: a server started on an empty `_build` compiles every
    # dependency cold and holds the build lock generation then waits on.
    @tag subject:
           "Lagrange.Hosting.Schema/every-start-copies-prebuilt-dependencies-before-fetches"
    test "every start copies the prebuilt dependencies before it fetches" do
      copy = Schema.prewarm_command()

      for script <- [MaterializedApp.start_script(), MaterializedApp.slot_script("b", 4001)] do
        assert {at, _} = :binary.match(script, copy)
        assert {fetch, _} = :binary.match(script, "mix deps.get")
        assert at < fetch
      end
    end

    @tag subject: "Lagrange.Hosting.Schema/slot-serves-visitors-without-preview-s-debugging"
    test "a slot serves visitors without the preview's debugging" do
      launcher = MaterializedApp.launcher("b")

      assert launcher =~ "debug_errors: false"
      assert launcher =~ "code_reloader: false"
      assert launcher =~ "reloadable_apps: []"
      assert launcher =~ "live_reload: []"
      assert launcher =~ "watchers: []"
      assert launcher =~ ":debug_heex_annotations, false"
      assert launcher =~ ":debug_attributes, false"
      assert launcher =~ "#{inspect(Lagrange.Hosting.Schema.inspector_flag())}, false"
      assert launcher =~ ~s|System.get_env("LAGRANGE_SECRET_KEY_BASE")|
      assert launcher =~ "secret_key_base: secret"

      {put, _} = :binary.match(launcher, ":debug_heex_annotations, false")
      {compile, _} = :binary.match(launcher, ~s|Mix.Task.run("compile", ["--force"])|)
      {start, _} = :binary.match(launcher, "Application.ensure_all_started(app)")
      assert put < compile and compile < start
    end

    @tag subject: "Lagrange.Hosting.Schema/slot-compiles-served-build-apart-publish-steps"
    test "a slot compiles its served build apart from the one publish steps compile" do
      script = MaterializedApp.slot_script("b", 4001)

      assert script =~ "cp -a _build/dev/. _build/published/"
      assert script =~ "MIX_BUILD_PATH=/workspace/.slots/b/_build/published"
      assert script =~ "mix run --no-compile --no-start --no-halt"
      assert MaterializedApp.start_script() =~ "mix phx.server"
    end

    @tag subject: "Lagrange.Hosting.Schema/launcher-line-elixir-single-quote"
    test "the launcher is one line of Elixir with no single quote" do
      launcher = MaterializedApp.launcher("a")

      refute launcher =~ "'"
      refute launcher =~ "\n"
      assert {:ok, _} = Code.string_to_quoted(launcher)
    end
  end

  describe "a release that exits with an error" do
    @describetag tmp_dir: Gatehouse.Tests.TmpDir.run()

    @tag subject: "Lagrange.Hosting.MaterializedApp/crashed-release-starts-from-source"
    test "moves the release aside and starts the slot from source", %{tmp_dir: tmp} do
      slot = Path.join(tmp, ".slots/b")
      bin = Path.join(tmp, "bin")
      File.mkdir_p!(Path.join(slot, "_release/bin"))
      File.mkdir_p!(bin)
      fifo = Path.join(tmp, "from-source")
      {_, 0} = System.cmd("mkfifo", [fifo])

      executable!(Path.join(slot, "_release/bin/#{MaterializedApp.release()}"), "exit 1")

      executable!(Path.join(bin, "mix"), """
      case "$1" in run) echo run > #{fifo};; esac
      exit 0
      """)

      log = Path.join(tmp, "app.log")

      script =
        "b"
        |> MaterializedApp.slot_script(4101)
        |> String.replace(MaterializedApp.log_path("b"), log)
        |> String.replace("/workspace", tmp)

      assert {"started\n", 0} =
               System.cmd("sh", ["-c", script],
                 env: [{"PATH", bin <> ":" <> System.get_env("PATH")}],
                 stderr_to_stdout: true
               )

      assert read_fifo(fifo) == "run\n", "the slot never started from source"
      refute File.exists?(Path.join(slot, "_release"))
      assert File.exists?(Path.join(slot, "_release.failed/bin/#{MaterializedApp.release()}"))
      assert File.read!(log) =~ "the release exited with status 1; starting from source"
    end
  end

  # A writer that never comes leaves `cat` blocked; writing nothing ends it.
  defp read_fifo(fifo) do
    task = Task.async(fn -> System.cmd("cat", [fifo]) end)

    case Task.yield(task, 10_000) do
      {:ok, {out, 0}} ->
        out

      nil ->
        File.write!(fifo, "")
        Task.await(task)
        nil
    end
  end

  defp executable!(path, body) do
    File.write!(path, "#!/bin/sh\n" <> body <> "\n")
    File.chmod!(path, 0o755)
  end

  # A process whose argv carries `marker`, as `pkill -f` sees the one it is
  # meant to find. The trailing `:` stops `sh` exec-ing `sleep` and dropping
  # the argv.
  defp decoy(marker) do
    port =
      Port.open({:spawn_executable, "/bin/sh"}, [:binary, args: ["-c", "sleep 30; :", marker]])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-9", "#{pid}"], stderr_to_stdout: true) end)
    pid
  end

  defp lane, do: "t#{:erlang.unique_integer([:positive])}"

  defp alive?(pid),
    do: match?({_, 0}, System.cmd("kill", ["-0", "#{pid}"], stderr_to_stdout: true))
end
