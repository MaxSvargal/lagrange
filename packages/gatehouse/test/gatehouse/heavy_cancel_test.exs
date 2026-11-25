defmodule Gatehouse.HeavyCancelTest do
  use ExUnit.Case, async: true

  # protects: deployment/FR-393/S6, testing/FR-1324, a heavy run is ended by `cancel` with exit 130 and a note, a running one with its whole process tree and its seat, and an ended or lost run is refused and left as it is
  # protects: testing/FR-1354, `cancel` stops a running heavy run and every process it started, names the cancelling process and the note, and refuses an ended, lost or unknown run with exit 2

  import Gatehouse.HeavyQueueFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  describe "deployment/FR-393/S6" do
    @describetag scenario: "deployment/FR-393/S6"

    test "a queued ticket cancelled with a note makes wait exit 130 and holds the note", %{
      tmp_dir: dir
    } do
      context = queue(dir)
      enqueue(context, "H")
      holder = assert_started("H")
      a = enqueue(context, "A", hold: false)

      assert {out, 0} = heavy(context, ["cancel", a, "--note", "superseded by B"])
      assert out =~ "cancelled #{a}"

      ended = ticket(context, a)
      assert ended["state"] == "ended"
      assert ended["exit"] == 130

      assert {waited, 130} = heavy(context, ["wait", a])
      assert waited =~ "superseded by B"

      release(holder)
      refute_started(1_500)
    end

    test "an unknown id is refused with exit 2", %{tmp_dir: dir} do
      context = queue(dir)
      assert {out, 2} = heavy(context, ["cancel", "zz"])
      assert out =~ "no run with id zz"
    end
  end

  describe "testing/FR-1354/S1" do
    @describetag scenario: "testing/FR-1354/S1"

    test "a running run cancelled by its id ends 130 naming the cancel, its child gone, B next",
         %{tmp_dir: dir} do
      context = queue(dir)

      a =
        enqueue_script(context, """
        echo $$ > pid-A; sleep 300 & echo $! > child-A
        exec 3<>/dev/tcp/127.0.0.1/#{context.signal}; echo A >&3
        wait
        """)

      assert_started("A")
      b = enqueue(context, "B", hold: false)
      command = command_pid(context, "A")
      child = context.dir |> Path.join("child-A") |> File.read!() |> String.trim()
      assert alive?(command) and alive?(child)

      cwd = Path.join(dir, "elsewhere")
      File.mkdir_p!(cwd)
      assert {out, 0} = heavy(context, ["cancel", a, "--note", "wrong sha"], cd: cwd)
      assert out =~ "cancelled #{a}"
      assert ticket(context, a)["state"] == "ended"

      assert {waited, 130} = heavy(context, ["wait", a])

      ending =
        waited |> String.split("\n") |> Enum.filter(&(&1 =~ "heavy run #{a}:")) |> List.last()

      assert ending =~ ~r/cancelled by pid \d+ \(.*cancel.*\) in #{Regex.escape(cwd)}: wrong sha/
      refute alive?(command)
      refute alive?(child)

      assert_started("B")
      assert {_, 0} = heavy(context, ["wait", b])
    end
  end

  describe "testing/FR-1354/S2" do
    @describetag scenario: "testing/FR-1354/S2"

    @tag scenario: ["testing/FR-1354/S2", "deployment/FR-393/S6", "testing/FR-1324/S4"]
    test "an ended or lost ticket is refused with exit 2 and left unchanged", %{tmp_dir: dir} do
      context = queue(dir)
      holder_id = enqueue(context, "H")
      holder = assert_started("H")

      ended = enqueue(context, "E", hold: false, exit: 3)
      release(holder)
      assert {_, 3} = heavy(context, ["wait", ended])
      before_ended = ticket(context, ended)
      assert holder_id != ended

      assert {out, 2} = heavy(context, ["cancel", ended])
      assert out =~ "ended"
      assert ticket(context, ended) == before_ended

      lost = Map.put(before_ended, "state", "lost")
      File.write!(Path.join(context.queue, "#{ended}.json"), JSON.encode!(lost))
      assert {out, 2} = heavy(context, ["cancel", ended])
      assert out =~ "lost"
      assert ticket(context, ended) == lost
    end
  end

  describe "testing/FR-1324" do
    @describetag scenario: "testing/FR-1324"

    # A command that holds its seat with a child and a grandchild beside it.
    defp tree_command(context, name) do
      "sleep 300 & echo $! > child-#{name}; " <>
        "bash -c 'sleep 300 & echo $! > grand-#{name}; wait' & " <>
        script(context, name)
    end

    defp enqueue_tree(context, name) do
      {out, 0} = heavy(context, ["enqueue", "--", "/bin/bash", "-c", tree_command(context, name)])
      out |> String.split("\n", trim: true) |> List.last() |> String.trim()
    end

    defp pids(context, name) do
      for file <- ["pid-#{name}", "child-#{name}", "grand-#{name}"] do
        context.dir |> Path.join(file) |> read_pid(50)
      end
    end

    # The grandchild writes its file as it starts, which may be after the command signals.
    defp read_pid(path, tries) do
      case File.read(path) do
        {:ok, pid} when pid != "" ->
          String.trim(pid)

        _ when tries > 0 ->
          receive do
          after
            100 -> read_pid(path, tries - 1)
          end

        _ ->
          flunk("no pid in #{path}")
      end
    end

    # Dead for good: no process, or a zombie its parent has not reaped yet.
    defp dead?(pid) do
      case System.cmd("ps", ["-o", "stat=", "-p", pid], stderr_to_stdout: true) do
        {out, 0} -> String.starts_with?(String.trim(out), "Z")
        _ -> true
      end
    end

    defp assert_dead(pids, tries \\ 40) do
      case Enum.reject(pids, &dead?/1) do
        [] ->
          :ok

        alive when tries > 0 ->
          receive do
          after
            100 -> assert_dead(alive, tries - 1)
          end

        alive ->
          flunk("still alive: #{inspect(alive)}")
      end
    end

    @tag scenario: "testing/FR-1324/S1"
    test "a running run, its child and its grandchild stop; the ticket is ended 130 with the note",
         %{tmp_dir: dir} do
      context = queue(dir)
      id = enqueue_tree(context, "H")
      _holder = assert_started("H")
      all = pids(context, "H")

      assert {out, 0} = heavy(context, ["cancel", id, "--note", "bad base"])
      assert out =~ "cancelled #{id}"
      assert_dead(all)

      ended = ticket(context, id)
      assert ended["state"] == "ended"
      assert ended["exit"] == 130
      assert {waited, 130} = heavy(context, ["wait", id])
      assert waited =~ "bad base"
    end

    @tag scenario: "testing/FR-1324/S2"
    test "the seat is free at once: the next queued run starts and ends", %{tmp_dir: dir} do
      context = queue(dir)
      id = enqueue_tree(context, "H")
      _holder = assert_started("H")
      queued = enqueue(context, "A", hold: false)

      assert {_, 0} = heavy(context, ["cancel", id])
      assert_started("A")
      assert {_, 0} = heavy(context, ["wait", queued])
    end

    @tag scenario: "testing/FR-1324/S3"
    test "a command that ignores TERM is killed after the grace", %{tmp_dir: dir} do
      context = queue(dir)

      command =
        "trap '' TERM; echo $$ > pid-T; exec 3<>/dev/tcp/127.0.0.1/#{context.signal}; " <>
          "echo T >&3; while :; do sleep 1; done"

      {out, 0} = heavy(context, ["enqueue", "--", "/bin/bash", "-c", command])
      id = out |> String.split("\n", trim: true) |> List.last() |> String.trim()
      _holder = assert_started("T")
      pid = command_pid(context, "T")

      assert {_, 0} = heavy(context, ["cancel", id])
      assert_dead([pid], 200)
      assert ticket(context, id)["exit"] == 130
    end

    @tag scenario: "testing/FR-1324/S5"
    test "a run that ends as the cancel arrives keeps its own exit code", %{tmp_dir: dir} do
      context = queue(dir)

      command =
        "echo $$ > pid-R; exec 3<>/dev/tcp/127.0.0.1/#{context.signal}; echo R >&3; " <>
          "until [ -f go-R ]; do sleep 0.05; done; exit 7"

      {out, 0} = heavy(context, ["enqueue", "--", "/bin/bash", "-c", command])
      id = out |> String.split("\n", trim: true) |> List.last() |> String.trim()
      _socket = assert_started("R")

      # The cancel finds the run running and signals it only after it has
      # ended: the run waits for go-R, which the pause writes.
      script = """
      Application.ensure_all_started(:mix)
      Gatehouse.Config.put_override(:root, #{inspect(context.dir)})
      pause = fn ->
        File.write!(#{inspect(Path.join(context.dir, "go-R"))}, "")
        receive do
        after
          2_500 -> :ok
        end
      end
      IO.inspect(Gatehouse.HeavyRun.Queue.cancel(#{inspect(id)}, before_signal: pause))
      """

      {output, 0} =
        System.cmd("elixir", code_path() ++ ["-e", script],
          cd: context.dir,
          env: context.env,
          stderr_to_stdout: true
        )

      assert output =~ ":ok"
      assert ticket(context, id)["exit"] == 7
    end
  end

  defp code_path, do: Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])
end
