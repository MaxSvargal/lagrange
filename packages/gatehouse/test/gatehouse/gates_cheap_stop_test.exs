defmodule Gatehouse.GatesCheapStopTest do
  @moduledoc """
  `testing/FR-1308`: a red in the prepush cheap stage lets the cheap steps
  already started finish, stops every running step outside the stage and
  starts none, when the run stops at its first red (`testing/FR-1832`) and
  is not `--all` or `GATEHOUSE_CHEAP_STOP=0`.

  The stub steps end when a conductor releases them, one at a time, each
  once the step before has landed: the order of the spec's times, with no
  clock.
  """
  # protects: testing/FR-1308, a cheap red that lets affected start or boundary.packages run on, or that drops the other cheap steps' findings; testing/FR-1832/S3, a cheap red that stops a run that keeps going
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, Gates, GitFixture}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gib 1024 * 1024 * 1024
  @first_ms 5_000
  @cheap ~w(loop.rehearsal text openspec.check)
  @expensive ~w(compile affected boundary.packages)
  @stops %{"GATEHOUSE_KEEP_GOING" => "0"}
  @today ~D[2026-12-04]
  @owned [change: "fr1308-fixture", until: @today]

  defmodule Gate do
    @moduledoc false
    def steps(_gate), do: :persistent_term.get(__MODULE__)
  end

  setup %{tmp_dir: dir} do
    port = Gatehouse.Ports.heavy_port()

    Config.put_scoped(:heavy_port, port)
    Config.put_scoped(:disk_floor_env, :unset)
    Config.put_scoped(:root, dir)
    Config.put_scoped(:docker_free_bytes, {:ok, 100 * @gib})
    # A run that stops at its first red (testing/FR-1832).
    Config.put_scoped(:cheap_env, @stops)
    GitFixture.repo!(dir, %{"a.txt" => "a\n", ".gitignore" => "/_build/\n"})
    File.mkdir_p!(Path.join([dir, "openspec/changes", @owned[:change]]))

    on_exit(fn -> :persistent_term.erase(Gate) end)

    write_events(dir)
    {:ok, dir: dir}
  end

  # Five passes each: the cheap steps at 12 s, the others at 500 s, and
  # `new_step` with four, outside the stage.
  defp write_events(dir) do
    rows =
      for(step <- @cheap, _ <- 1..5, do: {step, 12.0}) ++
        for(step <- @expensive, _ <- 1..5, do: {step, 500.0}) ++
        for _ <- 1..4, do: {"new_step", 3.0}

    lines =
      for {{step, seconds}, n} <- Enum.with_index(rows) do
        data = %{"gate" => "prepush", "step" => step, "status" => "ok", "seconds" => seconds}
        event = %{"v" => 1, "id" => "fixture#{n}", "kind" => "gate_step", "data" => data}
        [JSON.encode!(event), "\n"]
      end

    path = Path.join(dir, ".git/gatehouse/events.jsonl")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, lines)
  end

  # The conductor: once every step of `first` has started, it releases each
  # step of `order` in turn, after the one before it landed, and logs what
  # it sees until asked for the log. A step of `first` that has not started
  # in `@first_ms` of quiet after a start holds nothing back, so a gate that holds
  # a step fails an assertion, not the test timeout.
  defp conductor(first, order) do
    spawn_link(fn -> conduct(%{first: first, order: order, waiting: nil, pids: %{}, log: []}) end)
  end

  defp conduct(state) do
    state = release(state)

    receive do
      {:started, name, pid, info} ->
        conduct(%{
          state
          | pids: Map.put(state.pids, name, pid),
            log: [{:started, name, info} | state.log]
        })

      {:landed, name, status, at} ->
        waiting = if state.waiting == name, do: nil, else: state.waiting
        conduct(%{state | waiting: waiting, log: [{:landed, name, status, at} | state.log]})

      {:log, from} ->
        send(from, {:log, Enum.reverse(state.log)})
    after
      quiet(state) -> conduct(%{state | first: []})
    end
  end

  defp release(%{waiting: nil, order: [name | rest], pids: pids} = state)
       when is_map_key(pids, name) do
    if Enum.all?(state.first, &Map.has_key?(pids, &1)) do
      send(pids[name], :go)
      %{state | waiting: name, order: rest}
    else
      state
    end
  end

  defp release(state), do: state

  # The quiet after which `first` holds nothing back: counted from a step's
  # start, so the gate's own setup never counts.
  defp quiet(%{first: [_ | _], pids: pids}) when pids != %{}, do: @first_ms
  defp quiet(_state), do: :infinity

  # A step that tells the conductor when it started and gives `outcome` once released.
  # A red needing a step beyond `compile` is no fast red (`testing/FR-1321`);
  # `deps.sync` is no step here, so it orders and blocks nothing.
  @beyond_compile ["deps.sync"]

  defp stub(conductor, name, outcome, opts \\ []) do
    run = fn _argv ->
      send(conductor, {:started, name, self(), System.monotonic_time(:millisecond)})

      receive do
        :go -> outcome
      end
    end

    %Gatehouse.Step{
      name: name,
      run: run,
      fix: nil,
      after: [],
      needs: opts[:needs] || [],
      warns: opts[:warns]
    }
  end

  # The run of S1: `loop.rehearsal` fails first (`rehearsal:` its outcome), `text` and `openspec.check`
  # pass with findings after it, and `affected` waits for `compile`.
  defp s1(opts \\ []) do
    c = conductor(@cheap ++ ["compile"], Keyword.get(opts, :order, @cheap))

    steps = [
      stub(
        c,
        "loop.rehearsal",
        Keyword.get(opts, :rehearsal, {:error, "loop.rehearsal finding"})
      ),
      stub(c, "text", {:warned, "text finding"}, warns: @owned),
      stub(c, "openspec.check", {:warned, "openspec.check finding"}, warns: @owned),
      stub(c, "compile", :ok),
      stub(c, "affected", :ok, needs: ["compile"])
    ]

    {c, steps}
  end

  # Runs the prepush over `steps`: whether it raised, its summary rows by
  # step, its error lines and the conductor's log.
  defp prepush(conductor, steps, opts \\ []) do
    :persistent_term.put(Gate, steps)
    File.rm(Path.join(Config.root(), "_build/prepush.passed"))
    # A pass under a step key (testing/FR-1343) would report the next run's
    # steps cached, unstarted: each run here starts from no recorded pass.
    File.rm_rf(Gatehouse.StepKey.store(Config.root()))
    Config.put_scoped(:env, %{"GATEHOUSE_ALL" => if(opts[:all], do: "1")})

    landed = fn result ->
      send(
        conductor,
        {:landed, result.step.name, result.status, System.monotonic_time(:millisecond)}
      )
    end

    raised =
      try do
        Gates.main(
          :prepush,
          [gates: Gate],
          [free: 40 * @gib, on_result: landed, today: @today] ++ opts
        )

        false
      rescue
        Mix.Error -> true
      end

    send(conductor, {:log, self()})
    assert_receive {:log, log}, 5_000
    messages = drain([])

    summary =
      Enum.find_value(messages, "", fn
        {:info, "\nprepush:\n" <> rows} -> rows
        _ -> nil
      end)

    # A row is indented by two spaces; the error lines under a failed row
    # (`testing/FR-1322`) by four, and are not rows.
    rows =
      for line <- String.split(summary, "\n", trim: true),
          [_, name, rest] <- [Regex.run(~r/^  (\S+)\s+(.*)$/, line) || []],
          into: %{},
          do: {name, String.trim(rest)}

    %{
      raised: raised,
      rows: rows,
      errors: for({:error, line} <- messages, do: line),
      started: for({:started, name, _info} <- log, do: name),
      log: log
    }
  end

  defp drain(messages) do
    receive do
      {:mix_shell, kind, [line]} when kind in [:info, :error] ->
        drain([{kind, IO.iodata_to_binary(line)} | messages])
    after
      0 -> Enum.reverse(messages)
    end
  end

  defp alive?(os_pid) do
    case System.cmd("ps", ["-o", "stat=", "-p", Integer.to_string(os_pid)],
           stderr_to_stdout: true
         ) do
      {stat, 0} -> not String.starts_with?(String.trim(stat), "Z")
      _ -> false
    end
  end

  @tag scenario: "testing/FR-1308/S1"
  test "a cheap red keeps affected from starting and lets the other cheap steps finish" do
    {c, steps} = s1()
    run = prepush(c, steps)

    assert run.raised
    refute "affected" in run.started
    assert run.rows["loop.rehearsal"] =~ "FAILED"
    assert run.rows["text"] =~ "text finding"
    assert run.rows["openspec.check"] =~ "openspec.check finding"
    assert run.rows["affected"] =~ "not run: cheap red in loop.rehearsal"
    assert run.rows["compile"] =~ "not run: cheap red in loop.rehearsal"
  end

  @tag scenario: "testing/FR-1308/S2"
  test "a running expensive step is stopped, its OS process with it, and records no pass", %{
    dir: dir
  } do
    c = conductor(["boundary.packages", "text"], ["text"])
    test = self()

    boundary = %Gatehouse.Step{
      name: "boundary.packages",
      after: [],
      fix: nil,
      run: fn _argv ->
        port =
          Port.open({:spawn_executable, "/bin/sh"}, [:exit_status, args: ["-c", "exec sleep 20"]])

        {:os_pid, os_pid} = Port.info(port, :os_pid)
        send(c, {:started, "boundary.packages", self(), os_pid})

        receive do
          {^port, {:exit_status, status}} -> send(test, {:boundary_exit, status})
        end
      end
    }

    run = prepush(c, [boundary, stub(c, "text", {:error, "text finding"})])
    [os_pid] = for {:started, "boundary.packages", os_pid} <- run.log, do: os_pid

    assert run.raised
    assert run.rows["boundary.packages"] =~ "not run: cheap red in text"
    # A stopped step sends nothing, or the status of a killed sleep; 0 is a
    # sleep that ran its 20 s to the end.
    exit = receive(do: ({:boundary_exit, status} -> status), after: (0 -> :stopped))
    assert exit != 0, "boundary.packages ran its sleep to the end"
    refute alive?(os_pid)

    ledger =
      case File.read(Gates.ledger(:prepush, dir)) do
        {:ok, text} -> text
        {:error, _} -> ""
      end

    refute ledger =~ "boundary.packages"
  end

  @tag scenario: "testing/FR-1832/S3"
  test "a cheap red stops nothing unless the run stops at its first red" do
    for env <- [%{}, %{"GATEHOUSE_KEEP_GOING" => "1"}] do
      Config.put_scoped(:cheap_env, env)
      {c, steps} = s1(order: @cheap ++ ["compile", "affected"])
      run = prepush(c, steps)

      assert run.raised
      assert "affected" in run.started
      assert run.rows["loop.rehearsal"] =~ "FAILED"
      assert run.rows["affected"] =~ ~r/^ok/
      refute Enum.any?(Map.values(run.rows), &(&1 =~ "cheap red"))
    end
  end

  @tag scenario: "testing/FR-1308/S4"
  test "--all and GATEHOUSE_CHEAP_STOP=0 run every step as without the rule" do
    for {opts, env} <- [{[all: true], @stops}, {[], Map.put(@stops, "GATEHOUSE_CHEAP_STOP", "0")}] do
      Config.put_scoped(:cheap_env, env)
      {c, steps} = s1(order: @cheap ++ ["compile", "affected"])
      run = prepush(c, steps, opts)

      assert run.raised
      assert "affected" in run.started
      assert run.rows["loop.rehearsal"] =~ "FAILED"
      assert run.rows["compile"] =~ ~r/^ok/
      assert run.rows["affected"] =~ ~r/^ok/
      refute Enum.any?(Map.values(run.rows), &(&1 =~ "cheap red"))
    end
  end

  # testing/FR-1308/S5: each step's start as the number of steps landed
  # before it and its milliseconds after the run's first start.
  defp starts(log) do
    t0 =
      Enum.find_value(log, fn
        {:started, _name, at} -> at
        _ -> nil
      end)

    log
    |> Enum.reduce({0, %{}}, fn
      {:landed, _name, _status, _at}, {landed, acc} -> {landed + 1, acc}
      {:started, name, at}, {landed, acc} -> {landed, Map.put(acc, name, {landed, at - t0})}
    end)
    |> elem(1)
  end

  @tag scenario: "testing/FR-1308/S5"
  test "a green run starts every step outside the cheap stage as it does without the rule" do
    [on, off] =
      for env <- [@stops, Map.put(@stops, "GATEHOUSE_CHEAP_STOP", "0")] do
        Config.put_scoped(:cheap_env, env)
        {c, steps} = s1(order: @cheap ++ ["compile", "affected"], rehearsal: :ok)
        run = prepush(c, steps)
        refute run.raised
        starts(run.log)
      end

    for name <- ["compile", "affected"] do
      {landed_on, at_on} = on[name]
      {landed_off, at_off} = off[name]

      assert landed_on == landed_off,
             "#{name} started after #{landed_on} landings, not #{landed_off}"

      assert abs(at_on - at_off) < 1_000
    end

    assert {0, _} = on["compile"]
  end

  @tag scenario: "testing/FR-1308/S6"
  test "an expensive red stops nothing" do
    c =
      conductor(["text", "boundary.packages", "affected"], [
        "text",
        "boundary.packages",
        "affected"
      ])

    # The scenario's red ends at 1,200 s; a stub ends at once, so it needs a
    # step beyond `compile` to stay outside `testing/FR-1321` (its S3).
    steps = [
      stub(c, "text", :ok),
      stub(c, "boundary.packages", {:error, "boundary finding"}, needs: @beyond_compile),
      stub(c, "affected", :ok)
    ]

    run = prepush(c, steps)

    assert run.raised
    assert run.rows["affected"] =~ ~r/^ok/
    assert run.rows["boundary.packages"] =~ "FAILED"
    assert Enum.any?(run.errors, &(&1 =~ "red: boundary.packages failed after"))
  end

  @tag scenario: "testing/FR-1309/S2"
  test "a step with fewer than 5 recorded passes stops no other step by its red" do
    c = conductor(["new_step", "compile"], ["new_step", "compile"])
    # Outside `testing/FR-1321` as in FR-1308/S6: the stage alone is judged.
    steps = [
      stub(c, "new_step", {:error, "new finding"}, needs: @beyond_compile),
      stub(c, "compile", :ok)
    ]

    run = prepush(c, steps)

    assert run.raised
    assert run.rows["new_step"] =~ "FAILED"
    assert run.rows["compile"] =~ ~r/^ok/
  end
end
