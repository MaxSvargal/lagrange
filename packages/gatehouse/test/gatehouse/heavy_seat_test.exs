defmodule Gatehouse.HeavySeatTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1346, a seat reports its load, its queue and its measured durations;
  # testing/FR-1348, a seat admits heavy work only under its load ceiling

  import Gatehouse.HeavyQueueFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  defp with_env(context, env), do: %{context | env: context.env ++ env}

  describe "testing/FR-1346/S1" do
    @describetag scenario: "testing/FR-1346/S1"

    test "the duration is the median of the last 5 green rows", %{tmp_dir: dir} do
      context = queue(dir)

      history(
        context,
        [{"prepush", 30, 1}] ++ for(s <- [700, 760, 780, 790, 800, 5000], do: {"prepush", s, 0})
      )

      assert %{"seconds" => 790, "samples" => 5, "source" => "history"} =
               seat(context)["durations"]["prepush"]
    end

    test "another project's rows and rows without a project do not count", %{tmp_dir: dir} do
      context = queue(dir)
      other = for s <- [100, 110, 120, 130, 140], do: {"prepush", s, 0, "Other.MixProject"}
      legacy = for s <- [150, 160, 170], do: {"prepush", s, 0, ""}
      own = for s <- [700, 760, 780], do: {"prepush", s, 0}
      history(context, other ++ legacy ++ own)

      assert %{"seconds" => 760, "samples" => 3, "source" => "history"} =
               seat(context)["durations"]["prepush"]
    end
  end

  describe "testing/FR-1346/S2" do
    @describetag scenario: "testing/FR-1346/S2"

    test "a cold kind falls back to the passed gate runs", %{tmp_dir: dir} do
      context = queue(dir)
      history(context, [{"prepush", 700, 0}])

      for seconds <- [6000, 6200, 6600, 6800] do
        data = %{"gate" => "prepush", "status" => "passed", "seconds" => seconds}
        :ok = Gatehouse.Events.append(dir, "gate_run", data, test: false)
      end

      failed = %{"gate" => "prepush", "status" => "failed", "seconds" => 10}
      :ok = Gatehouse.Events.append(dir, "gate_run", failed, test: false)

      assert %{"seconds" => 6400, "samples" => 4, "source" => "gate_run"} =
               seat(context)["durations"]["prepush"]
    end
  end

  describe "testing/FR-1837/S1" do
    @describetag scenario: "testing/FR-1837/S1"

    test "several sparse kinds share one read", %{tmp_dir: dir} do
      context = queue(dir)

      history(context, [
        {"step:affected", 40, 0},
        {"step:tree_guards", 20, 0},
        {"mix precommit", 300, 0}
      ])

      for {seconds, i} <- Enum.with_index([600, 620, 640, 660, 680, 700]) do
        event(dir, "gate_run", %{
          "gate" => "precommit",
          "status" => "passed",
          "seconds" => seconds
        })

        event(dir, "gate_step", step("affected", 10 + i * 2))
        event(dir, "gate_step", step("tree_guards", 100 + i * 20))
      end

      event(dir, "gate_run", %{"gate" => "precommit", "status" => "failed", "seconds" => 5})
      event(dir, "gate_step", %{step("affected", 9000) | "status" => "failed"})

      report = report(context, counting_reader())

      assert reads() == 1

      rows = Gatehouse.HeavyRun.Seat.history()

      for kind <- ["step:affected", "step:tree_guards", "mix precommit"] do
        alone = Gatehouse.HeavyRun.Seat.duration(kind, dir, rows)
        assert %{"source" => "gate_run", "samples" => 5} = alone
        assert report["durations"][kind] == alone, kind
      end

      assert report["durations"]["mix precommit"]["seconds"] == 660
      assert report["durations"]["step:affected"]["seconds"] == 16
      assert report["durations"]["step:tree_guards"]["seconds"] == 160
    end
  end

  describe "testing/FR-1837/S2" do
    @describetag scenario: "testing/FR-1837/S2"

    test "a seat whose history is full does not read the store", %{tmp_dir: dir} do
      context = queue(dir)

      history(
        context,
        for(
          kind <- ["prepush", "step:affected", "transport"],
          seconds <- [30, 40, 50],
          do: {kind, seconds, 0}
        )
      )

      event(dir, "gate_run", %{"gate" => "prepush", "status" => "passed", "seconds" => 900})

      report = report(context, counting_reader())

      assert reads() == 0
      assert map_size(report["durations"]) == 2

      for {_kind, duration} <- report["durations"],
          do: assert(%{"source" => "history", "seconds" => 40} = duration)
    end
  end

  defp event(dir, kind, data), do: :ok = Gatehouse.Events.append(dir, kind, data, test: false)

  defp step(name, seconds),
    do: %{"gate" => "precommit", "step" => name, "status" => "ok", "seconds" => seconds}

  defp report(context, read) do
    Gatehouse.Config.put_scoped(:env, Map.new(context.env))
    Gatehouse.HeavyRun.Seat.report(context.dir, read_events: read, ceiling: 1.0)
  end

  defp counting_reader do
    test = self()

    fn root, opts ->
      send(test, :events_read)
      Gatehouse.Events.read(root, opts)
    end
  end

  defp reads(count \\ 0) do
    receive do
      :events_read -> reads(count + 1)
    after
      0 -> count
    end
  end

  describe "testing/FR-1346/S3" do
    @describetag scenario: "testing/FR-1346/S3"

    test "the report holds the queue and the load, and changes nothing", %{tmp_dir: dir} do
      context = with_env(queue(dir), [{"GATEHOUSE_SEAT_CPUS", "14"}])
      load(context, 30)
      held = put_ticket(context, "running", "prepush", 300)
      first = put_ticket(context, "queued", "prepush", 20)
      second = put_ticket(context, "queued", "step:sobelow", 10)

      before =
        for file <- File.ls!(context.queue),
            do: {file, File.read!(Path.join(context.queue, file))}

      report = seat(context)

      assert report["cpus"] == 14
      assert report["load"] == 30.0
      assert report["ceiling"] == 21.0
      assert [%{"id" => ^held, "kind" => "prepush", "elapsed" => elapsed}] = report["held"]
      assert elapsed in 300..305
      assert [%{"id" => ^first}, %{"id" => ^second, "kind" => "step:sobelow"}] = report["queued"]

      assert before ==
               for(
                 file <- File.ls!(context.queue),
                 do: {file, File.read!(Path.join(context.queue, file))}
               )
    end

    test "the text report names the same", %{tmp_dir: dir} do
      context = with_env(queue(dir), [{"GATEHOUSE_SEAT_CPUS", "14"}])
      load(context, 30)
      {out, 0} = heavy(context, ["seat"])
      assert out =~ "14 CPUs, load 30, ceiling 21", out
    end

    test "with no seat set, the name is the whole host name the agent sends", %{tmp_dir: dir} do
      File.write!(Path.join(dir, ".gatehouse.exs"), "[]\n")
      {:ok, host} = :net.gethostname()

      assert Gatehouse.HeavyRun.Seat.name(dir) == to_string(host)
    end
  end

  describe "testing/FR-1346 the history row" do
    @describetag scenario: "testing/FR-1346/S1"

    test "a run that ends appends its kind, seconds and exit", %{tmp_dir: dir} do
      context = queue(dir)
      id = enqueue(context, "A", exit: 3)
      release(assert_started("A"))
      {_, 3} = heavy(context, ["wait", id])

      [row] =
        dir
        |> Path.join("gatehouse/seat-history.tsv")
        |> File.read!()
        |> String.split("\n", trim: true)

      project = Gatehouse.HeavyRun.Seat.project(dir)
      assert ["bash -c", _seconds, "3", "0.5", _at, ^project] = String.split(row, "\t")
    end
  end

  describe "testing/FR-1348/S1" do
    @describetag scenario: "testing/FR-1348/S1"

    test "over the ceiling a run waits, and starts once the load falls under it", %{tmp_dir: dir} do
      context = with_env(queue(dir), [{"GATEHOUSE_SEAT_CPUS", "14"}])
      load(context, 40)
      enqueue(context, "A")
      refute_started(3_000)

      {status, 0} = heavy(context, ["status"])
      assert status =~ "waiting: load 40 over ceiling 21", status

      load(context, 20)
      release(assert_started("A"))
    end
  end

  describe "testing/FR-1348/S2" do
    @describetag scenario: "testing/FR-1348/S2"

    test "the configured load per CPU wins over the environment", %{tmp_dir: dir} do
      context =
        with_env(queue(dir), [{"GATEHOUSE_SEAT_CPUS", "16"}, {"GATEHOUSE_LOAD_PER_CPU", "1.0"}])

      File.write!(Path.join(dir, ".gatehouse.exs"), "[heavy: [load_per_cpu: 2.0]]\n")
      assert seat(context)["ceiling"] == 32.0

      File.write!(Path.join(dir, ".gatehouse.exs"), "[]\n")
      assert seat(context)["ceiling"] == 16.0
    end

    test "a VM with fewer schedulers still counts the machine's CPUs" do
      machine = :erlang.system_info(:logical_processors_online)
      ebin = Path.dirname(:code.which(Gatehouse.HeavyRun.Seat))

      {out, 0} =
        System.cmd(
          "elixir",
          ["-pa", ebin, "-e", "IO.puts(Gatehouse.HeavyRun.Seat.cpus())"],
          env: [{"ERL_AFLAGS", "+S 1:1"}, {"GATEHOUSE_SEAT_CPUS", nil}]
        )

      assert String.to_integer(String.trim(out)) == min(machine, Gatehouse.HeavyRun.Seat.cpus())

      source = Path.expand("../../priv/mix/gate_slot.exs", __DIR__)

      {out, 0} =
        System.cmd(
          "elixir",
          [
            "-e",
            "Code.require_file(#{inspect(source)}); IO.puts(Gatehouse.GateSlot.machine_cpus())"
          ],
          env: [{"ERL_AFLAGS", "+S 1:1"}]
        )

      assert String.to_integer(String.trim(out)) == machine
    end
  end

  describe "the load reader" do
    @describetag scenario: "testing/FR-1348/S1"

    test "gate_slot.exs reads the same load as the seat", %{tmp_dir: dir} do
      source = Path.expand("../../priv/mix/gate_slot.exs", __DIR__)
      file = Path.join(dir, "loadavg")
      File.write!(file, "1 7.25 1\n")

      {out, 0} =
        System.cmd(
          "elixir",
          [
            "-e",
            "Code.require_file(#{inspect(source)}); IO.inspect(Gatehouse.GateSlot.Offload.load())"
          ],
          env: [{"GATEHOUSE_LOADAVG", file}]
        )

      # This test's own seams: no load number, so the reader takes the file.
      Gatehouse.Config.put_scoped(:loadavg, nil)
      Gatehouse.Config.put_scoped(:env, %{"GATEHOUSE_LOADAVG" => file})

      assert String.trim(out) == inspect(Gatehouse.HeavyRun.Seat.load())
      assert Gatehouse.HeavyRun.Seat.load() == 7.25
    end
  end
end
