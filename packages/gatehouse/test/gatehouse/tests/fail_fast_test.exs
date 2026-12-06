defmodule Gatehouse.Tests.FailFastTest do
  @moduledoc """
  A push gate's first failure is said and recorded as it ends, and stops the
  heavy work that has not started (`testing/FR-1123`).
  """
  # protects: testing/FR-1123: a container scenario that still takes its turn, or a tier
  # lane that still starts, after the gate is red, and a red said only at the gate's end
  use ExUnit.Case, async: true

  alias Gatehouse.{Events, GitFixture, Ports}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000
  @deadline 120_000

  # A push gate in its own BEAM over `steps`, run in `root`.
  @gate """
  Application.ensure_all_started(:mix)
  [root, steps, opts] = System.argv()
  {opts, _} = Code.eval_string(opts)

  for {key, value} <- [
        root: root,
        disk_floor_env: :unset,
        docker_free_bytes: {:ok, 100 * 1024 * 1024 * 1024},
        base_mirror: :none,
        cheap_env: %{}
      ],
      do: Gatehouse.Config.put_override(key, value)

  defmodule Fixture do
    def steps(_gate), do: :persistent_term.get(:steps)

    def suites(lanes, units, opts) do
      slots =
        Gatehouse.Tests.Lanes.slot_pool(
          units: units,
          free: fn -> nil end,
          turns: fn -> 2 end
        )

      Gatehouse.Tests.Lanes.run(
        lanes,
        nil,
        [root: Gatehouse.Config.root(), compile: false, compile_lanes: false, slots: slots] ++ opts
      )
    end

    def await(path), do: if(File.exists?(path), do: :ok, else: (Process.sleep(50); await(path)))
  end

  {steps, _} = Code.eval_file(steps)
  :persistent_term.put(:steps, steps)

  try do
    Gatehouse.Gates.main(:prepush, [gates: Fixture], [free: 40 * 1024 * 1024 * 1024] ++ opts)
    IO.puts("exit: green")
  rescue
    error in Mix.Error -> IO.puts("exit: red " <> error.message)
  end
  """

  setup %{tmp_dir: tmp} do
    root = Path.join(tmp, "repo")
    marks = Path.join(tmp, "marks")
    File.mkdir_p!(root)
    File.mkdir_p!(marks)
    GitFixture.repo!(root, %{"a.txt" => "a\n", ".gitignore" => "/_build/\n"})
    {:ok, root: root, marks: marks, tmp: tmp}
  end

  defp mark(ctx, name), do: Path.join(ctx.marks, name)
  defp code_path, do: Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

  # A lane whose script waits for the mark files of `wait`, then runs `body`.
  defp lane(ctx, name, wait, body, env \\ []) do
    path = Path.join(ctx.tmp, "#{name}.sh")

    waits =
      for mark <- wait,
          do:
            "i=0; until [ -e #{mark(ctx, mark)} ] || [ $i -ge 600 ]; do sleep 0.1; i=$((i+1)); done\n"

    File.write!(path, ["#!/bin/sh\n", waits, body])
    File.chmod!(path, 0o755)
    {name, "", {:script, path}, env}
  end

  # A fake container scenario: it asks for the only turn and, inside it, waits
  # for its release. One that is cancelled fails as a test of it would.
  defp scenario(ctx, name, wait, port) do
    script = """
    Application.ensure_all_started(:mix)
    Gatehouse.Config.put_override(:docker_free_bytes, {:ok, 100 * 1024 * 1024 * 1024})
    mark = &File.touch!(Path.join(#{inspect(ctx.marks)}, &1))
    mark.("#{name}.asking")

    ran =
      Gatehouse.HeavyRun.turn("#{name} scenario", fn ->
        mark.("#{name}.in")
        await = fn await -> if File.exists?(#{inspect(mark(ctx, name <> ".release"))}), do: :ok, else: (Process.sleep(50); await.(await)) end
        await.(await)
        mark.("#{name}.done")
      end)

    if ran == :cancelled do
      IO.puts("  1) test #{name} (Scenario.Test)\\n     test/#{name}_test.exs:3\\n")
      System.halt(2)
    end
    """

    exs = Path.join(ctx.tmp, "#{name}.exs")
    File.write!(exs, script)
    args = Enum.map_join(code_path() ++ [exs], " ", &"'#{&1}'")

    env = [
      {"GATEHOUSE_TIER_SCENARIOS", name},
      {"GATEHOUSE_HEAVY_PORT", "#{port}"},
      {"GATEHOUSE_HEAVY_RUN", nil},
      {"XDG_STATE_HOME", ctx.tmp}
    ]

    lane(ctx, name, wait, "exec elixir #{args}\n", env)
  end

  @unit_fails """
  printf '  1) test one (Unit.Test)\\n     test/unit_test.exs:3\\n\\n1 test, 1 failure\\n'
  exit 1
  """

  # The lanes of S1: a unit lane that fails while `one` holds the only turn
  # and `two` waits for it.
  defp s1_lanes(ctx) do
    port = Ports.heavy_port()

    [
      lane(ctx, "unit", ["one.in", "two.asking"], @unit_fails),
      scenario(ctx, "one", [], port),
      scenario(ctx, "two", ["one.in"], port)
    ]
  end

  # Starts the gate over the steps `source` evaluates to.
  defp gate(ctx, source, env, opts \\ []) do
    steps = Path.join(ctx.tmp, "steps.exs")
    File.write!(steps, source)

    env =
      [
        {"GATEHOUSE_HEAVY_PORT", "#{Ports.heavy_port()}"},
        {"GATEHOUSE_MACHINE_SLOTS", "8"},
        {"XDG_STATE_HOME", ctx.tmp},
        {"GATEHOUSE_HEAVY_RUN", nil},
        {"GATEHOUSE_HEAVY_RUNS", nil},
        {"GATEHOUSE_HOST_HEAVY_RUNS", nil},
        {"GATEHOUSE_MACHINE_SLOT", nil},
        {"GATEHOUSE_TEST_PASSES", nil},
        {"GATEHOUSE_KEEP_GOING", "0"},
        {"GATEHOUSE_ALL", nil},
        {"GATEHOUSE_FAIL_FAST", nil}
      ]
      |> Keyword.new(fn {k, v} -> {String.to_atom(k), v} end)
      |> Keyword.merge(Enum.map(env, fn {k, v} -> {String.to_atom(k), v} end))
      |> Enum.map(fn
        {k, nil} -> {to_charlist(k), false}
        {k, v} -> {to_charlist(k), to_charlist(v)}
      end)

    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:line, 8192},
        {:args, code_path() ++ ["-e", @gate, ctx.root, steps, inspect(opts)]},
        {:cd, ctx.root},
        {:env, env}
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-9", to_string(pid)], stderr_to_stdout: true) end)
    port
  end

  defp suites(lanes, units, opts \\ []) do
    """
    [%Gatehouse.Step{
      name: "suites",
      after: [],
      load: :steady,
      fix: {:edit, "x"},
      run: fn _ -> Fixture.suites(#{inspect(lanes, limit: :infinity)}, #{units}, #{inspect(opts)}) end
    }]
    """
  end

  # The gate's lines up to the first that holds `text`.
  defp until(port, text, seen \\ []) do
    receive do
      {^port, {:data, {_eol, line}}} ->
        seen = [line | seen]
        if line =~ text, do: Enum.reverse(seen), else: until(port, text, seen)

      {^port, {:exit_status, _}} ->
        flunk("the gate ended before #{inspect(text)}:\n" <> Enum.join(Enum.reverse(seen), "\n"))
    after
      @deadline ->
        flunk("no #{inspect(text)} in:\n" <> Enum.join(Enum.reverse(seen), "\n"))
    end
  end

  defp ended(port), do: port |> until("exit: ") |> Enum.join("\n")

  defp lane_red(ctx), do: Events.read(ctx.root, kind: "lane_red", with_test: true)

  @tag scenario: "testing/FR-1123/S1"
  test "a red unit lane is said and recorded at once and cancels the waiting scenario",
       ctx do
    port = gate(ctx, suites(s1_lanes(ctx), 3), [])

    until(port, "red: suites: lane unit failed, first in test/unit_test.exs:3")
    refute File.exists?(mark(ctx, "one.done"))

    assert [%{"data" => red}] = lane_red(ctx)
    assert red["step"] == "suites"
    assert red["lane"] == "unit"
    assert red["file"] == "test/unit_test.exs"
    assert red["test"] == "test/unit_test.exs:3"

    until(port, "two: heavy run: not run: two scenario, the gate is red in lane unit")
    File.touch!(mark(ctx, "one.release"))
    out = ended(port)

    assert out =~ "exit: red"
    assert out =~ "the suite failed in: unit"
    assert out =~ ~r/not started after the first failure, in unit .*: two/
    assert File.exists?(mark(ctx, "one.done"))
    refute File.exists?(mark(ctx, "two.in"))
  end

  @tag scenario: "testing/FR-1123/S2"
  test "a failed static step beside the suites starts no further heavy-tier lane", ctx do
    lanes = [
      lane(ctx, "unit", ["unit.release"], "touch #{mark(ctx, "unit.done")}\n"),
      lane(ctx, "heavy", [], "touch #{mark(ctx, "heavy.in")}\n", [
        {"GATEHOUSE_TIER_SCENARIOS", "heavy"}
      ])
    ]

    lanes = Enum.map(lanes, &mark_start(ctx, &1))

    steps = """
    #{suites(lanes, 1)} ++
      [%Gatehouse.Step{
        name: "static",
        after: [],
        load: :steady,
        fix: {:edit, "the static file"},
        run: fn _ ->
          Fixture.await(#{inspect(mark(ctx, "unit.start"))})
          {:error, "lib/a.ex:1: static finding"}
        end
      }]
    """

    port = gate(ctx, steps, [], all: true)
    until(port, "red: static failed after")
    File.touch!(mark(ctx, "unit.release"))
    out = ended(port)

    assert File.exists?(mark(ctx, "unit.done"))
    refute File.exists?(mark(ctx, "heavy.in"))
    assert out =~ ~r/static\s+FAILED/
    assert out =~ ~r/suites\s+skipped\s.*not run, the gate is red in step static .*: heavy/
    assert out =~ ~r/exit: red .*static/
    refute out =~ ~r/exit: red .*suites/
  end

  defp mark_start(ctx, {name, dir, {:script, path}, env}) do
    [first, rest] = path |> File.read!() |> String.split("\n", parts: 2)
    File.write!(path, [first, "\ntouch ", mark(ctx, name <> ".start"), "\n", rest])
    {name, dir, {:script, path}, env}
  end

  @tag scenario: "testing/FR-1123/S3"
  test "keep going says the failure at once and runs both scenarios", ctx do
    port = gate(ctx, suites(s1_lanes(ctx), 3), [{"GATEHOUSE_KEEP_GOING", "1"}])

    until(port, "red: suites: lane unit failed, first in test/unit_test.exs:3")
    refute File.exists?(mark(ctx, "one.done"))
    assert [_] = lane_red(ctx)

    for name <- ~w(one two), do: File.touch!(mark(ctx, name <> ".release"))
    assert ended(port) =~ "exit: red"
    for name <- ~w(one two), do: assert(File.exists?(mark(ctx, name <> ".done")))
  end

  @tag scenario: "testing/FR-1123/S4"
  test "a cheap red of a run that stops at its first red starts neither scenario", ctx do
    write_cheap(ctx, "text")
    heavy = Ports.heavy_port()
    lanes = [scenario(ctx, "one", [], heavy), scenario(ctx, "two", [], heavy)]

    steps = """
    [%Gatehouse.Step{
      name: "text",
      after: [],
      load: :steady,
      fix: {:edit, "x"},
      run: fn _ -> {:error, "text finding"} end
    }] ++ (#{suites(lanes, 2)} |> Enum.map(&%{&1 | after: ["text"]}))
    """

    port = gate(ctx, steps, [])
    until(port, "red: text failed after")
    out = ended(port)
    assert [_] = Events.read(ctx.root, kind: "step_red", with_test: true)

    assert out =~ ~r/suites\s+skipped.*not run, the gate is red in step text/
    assert out =~ "exit: red"
    for name <- ~w(one two), do: refute(File.exists?(mark(ctx, name <> ".asking")))
  end

  # Five passes of `step` at 12 s, so the gate measures it cheap.
  defp write_cheap(ctx, step) do
    lines =
      for n <- 1..5 do
        data = %{"gate" => "prepush", "step" => step, "status" => "ok", "seconds" => 12.0}
        event = %{"v" => 1, "id" => "fixture#{n}", "kind" => "gate_step", "data" => data}
        [JSON.encode!(event), "\n"]
      end

    path = Path.join(ctx.root, ".git/gatehouse/events.jsonl")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, lines)
  end
end
