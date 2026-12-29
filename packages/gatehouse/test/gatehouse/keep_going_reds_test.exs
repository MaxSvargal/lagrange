defmodule Gatehouse.KeepGoingRedsTest do
  @moduledoc """
  `testing/FR-1832`: a gate runs every step past a red unless the run stops
  at its first red. `testing/FR-1833`: each red is said on stderr and
  appended to `.gatehouse/reds.jsonl` the moment it lands, and a run's start
  empties that record.
  """
  # protects: testing/FR-1832, a prepush that stops at a red by default or keeps going under --stop-at-first-red; testing/FR-1833, a red held back until the run ends, a record missing its step, file or line, or one a new run keeps
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, Gates, GitFixture, Reds}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gib 1024 * 1024 * 1024

  defmodule Gate do
    @moduledoc false
    def steps(_gate), do: :persistent_term.get(__MODULE__)
  end

  setup %{tmp_dir: dir} do
    Config.put_scoped(:heavy_port, Gatehouse.Ports.heavy_port())
    Config.put_scoped(:disk_floor_env, :unset)
    Config.put_scoped(:root, dir)
    Config.put_scoped(:docker_free_bytes, {:ok, 100 * @gib})
    Config.put_scoped(:cheap_env, %{})
    Config.put_scoped(:env, %{"GATEHOUSE_KEEP_GOING" => nil})
    GitFixture.repo!(dir, %{"a.txt" => "a\n", ".gitignore" => "/_build/\n"})
    on_exit(fn -> :persistent_term.erase(Gate) end)
    {:ok, dir: dir}
  end

  # Steps run one after another in list order; each tells the test it started.
  defp step(name, outcome) do
    test = self()

    run = fn _argv ->
      send(test, {:started, name})
      if is_function(outcome, 0), do: outcome.(), else: outcome
    end

    %Gatehouse.Step{name: name, run: run, fix: nil}
  end

  defp prepush(steps, opts \\ []) do
    :persistent_term.put(Gate, steps)

    raised =
      try do
        Gates.main(:prepush, [gates: Gate], [free: 40 * @gib] ++ opts)
        false
      rescue
        Mix.Error -> true
      end

    %{raised: raised, messages: drain([])}
  end

  defp drain(messages) do
    receive do
      {:mix_shell, kind, [line]} -> drain([{kind, IO.iodata_to_binary(line)} | messages])
      {:started, name} -> drain([{:started, name} | messages])
      {:during, text} -> drain([{:during, text} | messages])
    after
      0 -> Enum.reverse(messages)
    end
  end

  defp rows(messages) do
    summary =
      Enum.find_value(messages, "", fn
        {:info, "\nprepush:\n" <> rows} -> rows
        _ -> nil
      end)

    for line <- String.split(summary, "\n", trim: true),
        [_, name, rest] <- [Regex.run(~r/^  (\S+)\s+(.*)$/, line) || []],
        into: %{},
        do: {name, String.trim(rest)}
  end

  defp started(messages), do: for({:started, name} <- messages, do: name)

  defp three do
    [
      step("one", {:error, "one finding"}),
      step("two", {:error, "two finding"}),
      step("three", :ok)
    ]
  end

  @tag scenario: "testing/FR-1832/S1"
  test "by default every step runs past a red and the summary lists each red" do
    run = prepush(three())
    rows = rows(run.messages)

    assert run.raised
    assert started(run.messages) == ~w(one two three)
    assert rows["one"] =~ "FAILED"
    assert rows["two"] =~ "FAILED"
    assert rows["three"] =~ ~r/^ok/
  end

  @tag scenario: "testing/FR-1832/S2"
  test "--stop-at-first-red and GATEHOUSE_KEEP_GOING=0 stop at the first red", %{dir: dir} do
    Config.put_scoped(:cheap_env, %{"GATEHOUSE_KEEP_GOING" => "0"})
    run = prepush(three())

    assert run.raised
    assert started(run.messages) == ["one"]
    assert rows(run.messages)["two"] =~ "not run: cheap red in one"

    Config.put_scoped(:cheap_env, nil)
    File.write!(Path.join(dir, ".gatehouse.exs"), "[gates: #{inspect(Gate)}]\n")
    :persistent_term.put(Gate, three())

    assert_raise Mix.Error, fn ->
      Mix.Tasks.Gatehouse.Run.run(["prepush", "--stop-at-first-red"])
    end

    messages = drain([])
    assert started(messages) == ["one"]
    assert rows(messages)["three"] =~ "not run: cheap red in one"
  end

  @tag scenario: "testing/FR-1308/S3"
  test "--stop-at-first-red stops a run whose environment keeps going", %{dir: dir} do
    Config.put_scoped(:env, %{"GATEHOUSE_KEEP_GOING" => "1"})
    Config.put_scoped(:cheap_env, nil)
    File.write!(Path.join(dir, ".gatehouse.exs"), "[gates: #{inspect(Gate)}]\n")
    :persistent_term.put(Gate, three())

    assert_raise Mix.Error, fn ->
      Mix.Tasks.Gatehouse.Run.run(["prepush", "--stop-at-first-red"])
    end

    messages = drain([])
    assert started(messages) == ["one"]
    assert rows(messages)["two"] =~ "not run: cheap red in one"
  end

  @tag scenario: "testing/FR-1833/S1"
  test "a red is said and recorded before the run ends", %{dir: dir} do
    test = self()
    red = "  1) test a red (ATest)\n     test/a_test.exs:12\n     Assertion with == failed"

    slow = fn ->
      send(test, {:during, File.read!(Reds.path(dir))})
      :ok
    end

    run = prepush([step("tests", {:error, red}), step("slow", slow)])

    assert run.raised

    {before, [{:during, during} | _]} =
      Enum.split_while(run.messages, &(not match?({:during, _}, &1)))

    assert {:error, "gatehouse: red tests: 1) test a red (ATest)"} in before

    assert [row] = during |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)
    assert %{"step" => "tests", "file" => "test/a_test.exs", "line" => 12} = row
    assert row["failure"] == "1) test a red (ATest)"
    assert {:ok, _at, 0} = DateTime.from_iso8601(row["at"])
  end

  @tag scenario: "testing/FR-1833/S2"
  test "a run's start empties the record, which git does not see", %{dir: dir} do
    File.mkdir_p!(Path.dirname(Reds.path(dir)))
    File.write!(Reds.path(dir), ~s({"step":"old"}\n))

    run = prepush([step("one", :ok)])

    refute run.raised
    assert File.read!(Reds.path(dir)) == ""
    assert {"", 0} = System.cmd("git", ["status", "--porcelain"], cd: dir)
  end
end
