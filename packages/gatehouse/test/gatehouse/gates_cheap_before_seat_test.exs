defmodule Gatehouse.GatesCheapBeforeSeatTest do
  @moduledoc """
  `testing/FR-1318`: a prepush that would wait for a seat first runs the
  cheap steps whose prerequisites all lie in the cheap stage, holding no
  seat; a red among them ends the run with no seat wait.
  `testing/FR-1319`: the seat run then skips each early step that passed
  on the same tree, or on the same inputs for a step with `paths:`.

  Both host seats are held by a holder process of the test, which frees
  them when the test says: after an early step lands, or after a delay. A
  stub step tells the test when it started, so each assertion compares the
  starts with the moment the seats were freed.
  """
  # protects: testing/FR-1318, a prepush red on a cheap step that waits for a host seat first, or a cheap step that needs the build run outside the seat; testing/FR-1319, the seat run rerunning an early pass on the same tree or inputs
  # Sync: it sets the gate root, the heavy-run port, the host seats and the cheap settings.
  use ExUnit.Case, async: false

  alias Gatehouse.{Config, Gates, GitFixture}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gib 1024 * 1024 * 1024
  @cheap ~w(loop.rehearsal text)
  @expensive ~w(compile affected)

  defmodule Gate do
    @moduledoc false
    def steps(_gate), do: :persistent_term.get(__MODULE__)
  end

  setup %{tmp_dir: dir} do
    {:ok, socket} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
    {:ok, port} = :inet.port(socket)
    :gen_tcp.close(socket)
    host = Gatehouse.Ports.free_block(4) + 2

    Config.put_override(:host_seats, [host, host - 2])
    Config.put_override(:heavy_port, port)
    Config.put_override(:heavy_wait_ms, 20_000)
    Config.put_override(:disk_floor_env, :unset)
    Config.put_override(:root, dir)
    Config.put_override(:docker_free_bytes, {:ok, 100 * @gib})
    Config.put_override(:cheap_env, %{})
    GitFixture.repo!(dir, %{"a.txt" => "a\n", "b.txt" => "b\n", ".gitignore" => "/_build/\n"})

    on_exit(fn ->
      :persistent_term.erase(Gate)

      for key <- [
            :root,
            :docker_free_bytes,
            :heavy_port,
            :host_seats,
            :heavy_wait_ms,
            :disk_floor_env,
            :cheap_env
          ],
          do: Config.delete_override(key)
    end)

    write_events(dir)
    {:ok, dir: dir, holder: hold([host, host - 2])}
  end

  # Five passes each: the cheap steps at 12 s, the others at 500 s.
  defp write_events(dir) do
    rows =
      for(step <- @cheap, _ <- 1..5, do: {step, 12.0}) ++
        for step <- @expensive, _ <- 1..5, do: {step, 500.0}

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

  # The other runs: a process holding both host seats until it gets
  # `{:free, change}`, when it calls `change`, frees them and tells the test.
  defp hold(ports) do
    test = self()

    holder =
      spawn(fn ->
        sockets =
          for port <- ports do
            {:ok, socket} = :gen_tcp.listen(port, ip: {127, 0, 0, 1}, active: false)
            socket
          end

        send(test, :held)

        receive do
          {:free, change} ->
            change.()
            Enum.each(sockets, &:gen_tcp.close/1)
            send(test, {:freed, now()})
        end
      end)

    assert_receive :held, 5_000
    on_exit(fn -> Process.exit(holder, :kill) end)
    holder
  end

  defp now, do: System.monotonic_time(:microsecond)

  # A step that tells the test when it started, then gives `outcome`.
  defp stub(name, outcome, opts \\ []) do
    test = self()

    run = fn _argv ->
      send(test, {:started, name, now()})
      outcome
    end

    %Gatehouse.Step{
      name: name,
      run: run,
      fix: nil,
      after: [],
      needs: opts[:needs] || [],
      paths: opts[:paths]
    }
  end

  # An `on_result:` that frees the seats once each step of `names` landed.
  defp free_after(holder, names, change \\ fn -> :ok end) do
    fn result ->
      landed = [result.step.name | Process.get(:landed, [])]
      Process.put(:landed, landed)

      if Enum.all?(names, &(&1 in landed)) and not Process.get(:freeing, false) do
        Process.put(:freeing, true)
        send(holder, {:free, change})
      end
    end
  end

  # Runs the prepush over `steps`: how it ended, its milliseconds, its
  # summary rows by step, its error lines, each step's starts, when the
  # seats were freed and the `wait` events it recorded.
  defp prepush(steps, opts) do
    :persistent_term.put(Gate, steps)
    Process.delete(:landed)
    Process.delete(:freeing)
    File.rm(Path.join(Config.root(), "_build/prepush.passed"))
    began = now()

    outcome =
      try do
        Gates.main(:prepush, [gates: Gate], [free: 40 * @gib] ++ opts)
        :ok
      rescue
        Mix.Error -> :raised
      catch
        :exit, reason -> {:exit, reason}
      end

    ms = div(now() - began, 1_000)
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
      outcome: outcome,
      ms: ms,
      rows: rows,
      errors: for({:error, line} <- messages, do: line),
      starts: for({:started, name, at} <- messages, do: {name, at}),
      freed: Enum.find_value(messages, fn m -> match?({:freed, _}, m) && elem(m, 1) end),
      waits: waits(Config.root())
    }
  end

  defp drain(messages) do
    receive do
      {:mix_shell, kind, [line]} when kind in [:info, :error] ->
        drain([{kind, IO.iodata_to_binary(line)} | messages])

      {:started, _name, _at} = started ->
        drain([started | messages])

      {:freed, _at} = freed ->
        drain([freed | messages])
    after
      0 -> Enum.reverse(messages)
    end
  end

  defp waits(dir) do
    path = Path.join(dir, ".git/gatehouse/events.jsonl")

    for line <- String.split(File.read!(path), "\n", trim: true),
        %{"kind" => "wait"} = event <- [JSON.decode!(line)],
        do: event
  end

  # The steps of S1: `text` fails (`rehearsal:` the outcome of
  # `loop.rehearsal`), and `affected` waits for `compile`.
  defp s1(opts \\ []) do
    [
      stub("loop.rehearsal", Keyword.get(opts, :rehearsal, :ok)),
      stub("text", {:error, "text finding"}),
      stub("compile", :ok),
      stub("affected", :ok, needs: ["compile"])
    ]
  end

  @tag scenario: "testing/FR-1318/S1"
  test "a cheap red takes no seat" do
    Config.put_override(:heavy_wait_ms, 3_000)
    run = prepush(s1(), [])

    assert run.outcome == :raised, "the run ended #{inspect(run.outcome)}"
    assert run.ms < 60_000
    assert run.waits == []
    assert run.freed == nil
    assert run.rows["text"] =~ "FAILED"
    assert run.rows["compile"] =~ "not run: cheap red in text"
    assert run.rows["affected"] =~ "not run: cheap red in text"
    refute Enum.any?(run.starts, fn {name, _} -> name in @expensive end)
  end

  @tag scenario: "testing/FR-1318/S2"
  test "the findings of the whole early stage print" do
    Config.put_override(:heavy_wait_ms, 3_000)
    run = prepush(s1(rehearsal: {:error, "rehearsal finding"}), [])

    assert run.outcome == :raised, "the run ended #{inspect(run.outcome)}"
    assert Enum.any?(run.errors, &(&1 =~ "text failed:\ntext finding"))
    assert Enum.any?(run.errors, &(&1 =~ "loop.rehearsal failed:\nrehearsal finding"))
    assert run.rows["loop.rehearsal"] =~ "FAILED"
    assert run.rows["text"] =~ "FAILED"
  end

  @tag scenario: "testing/FR-1318/S3"
  test "a cheap step that needs the build stays for the seat", %{holder: holder} do
    steps = [
      stub("loop.rehearsal", :ok),
      stub("compile", :ok),
      stub("text", :ok, needs: ["compile"])
    ]

    run = prepush(steps, on_result: free_after(holder, ["loop.rehearsal"]))

    assert run.outcome == :ok, "the run ended #{inspect(run.outcome)}"
    assert run.freed, "the seats were never freed"
    [{"text", text_at}] = for {"text", _} = start <- run.starts, do: start
    [{"loop.rehearsal", early_at}] = for {"loop.rehearsal", _} = start <- run.starts, do: start
    assert early_at < run.freed
    assert text_at > run.freed, "text started #{run.freed - text_at} microseconds before the seat"
  end

  @tag scenario: "testing/FR-1318/S4"
  test "--all and GATEHOUSE_CHEAP_STOP=0 wait for their seat first", %{holder: first} do
    for {opts, env} <- [{[all: true], %{}}, {[], %{"GATEHOUSE_CHEAP_STOP" => "0"}}] do
      Config.put_override(:cheap_env, env)

      holder =
        if Process.alive?(first), do: first, else: hold(Gatehouse.HeavyRun.Records.host_seats())

      Process.send_after(holder, {:free, fn -> :ok end}, 1_500)
      run = prepush(s1(), opts)

      assert run.outcome == :raised, "the run ended #{inspect(run.outcome)}"
      assert run.freed, "the seats were never freed"
      assert run.starts != []

      for {name, at} <- run.starts,
          do:
            assert(
              at > run.freed,
              "#{name} started #{run.freed - at} microseconds before the seat"
            )

      refute Enum.any?(Map.values(run.rows), &(&1 =~ "cheap red"))
      assert run.rows["compile"] =~ ~r/^ok/
    end
  end

  defp starts_of(run, name), do: for({^name, at} <- run.starts, do: at)

  @tag scenario: "testing/FR-1319/S1"
  test "the seat run skips the passed steps", %{holder: holder} do
    steps = s1() |> List.replace_at(1, stub("text", :ok))
    run = prepush(steps, on_result: free_after(holder, @cheap))

    assert run.outcome == :ok, "the run ended #{inspect(run.outcome)}"
    assert run.freed, "the seats were never freed"

    for name <- @cheap do
      assert [at] = starts_of(run, name), "#{name} started #{length(starts_of(run, name))} times"
      assert at < run.freed
      assert run.rows[name] =~ ~r/^passed earlier/
      refute run.rows[name] =~ "on its inputs"
    end

    assert [compile_at] = starts_of(run, "compile")
    assert compile_at > run.freed
  end

  @tag scenario: "testing/FR-1319/S2"
  test "a changed tree reruns the steps whose key changed", %{holder: holder, dir: dir} do
    steps = [
      stub("loop.rehearsal", :ok, paths: ["a.txt"]),
      stub("text", :ok, paths: ["b.txt"]),
      stub("compile", :ok)
    ]

    change = fn -> File.write!(Path.join(dir, "a.txt"), "changed while it waits\n") end
    run = prepush(steps, on_result: free_after(holder, @cheap, change))

    assert run.outcome == :ok, "the run ended #{inspect(run.outcome)}"
    assert [early, again] = starts_of(run, "loop.rehearsal")
    assert early < run.freed and again > run.freed
    assert run.rows["loop.rehearsal"] =~ ~r/^ok/
    assert [_once] = starts_of(run, "text")
    assert run.rows["text"] =~ ~r/^passed earlier/
  end
end
