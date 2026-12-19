# protects: coding-loop/FR-10312 a finish or landing red whose every failure the base has passes; coding-loop/FR-10313 the base verdict is a recorded run, else one base run
defmodule Lagrange.Loop.InheritedRedTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Git, InheritedRed}

  @red %{
    step: "lint.comments",
    file: "lib/c1.ex",
    line: 1,
    message: "a narrative comment",
    fix: "delete the comment",
    owner: :agent
  }

  defp fixture(dir) do
    change =
      planned("status: approved\n", %{tasks: tasks(["1.1 Edit `lib/c1.ex` {tokens: 1000}"])})

    repo!(dir, %{"c" => change},
      config: "[models: [coder: \"opus\", fallback: \"sonnet\"], repairs: 2]",
      files: %{"lib/c1.ex" => "ok\n"}
    )
  end

  # The first `reds` prepush runs of the change are red.
  defp gate(reds) do
    counter = :counters.new(1, [])

    fn
      wt, "prepush", _base, _opts ->
        :counters.add(counter, 1, 1)
        if :counters.get(counter, 1) <= reds, do: red(wt), else: check(wt)

      wt, _gate, _base, _opts ->
        check(wt)
    end
  end

  defp red(wt),
    do: Map.merge(check(wt), %{findings: [@red], passed: false, failing: ["lint.comments"]})

  defp red_base do
    test = self()

    fn wt, _gate, _base, _opts ->
      send(test, :base_run)
      red(wt)
    end
  end

  defp base_runs(n \\ 0) do
    receive do
      :base_run -> base_runs(n + 1)
    after
      0 -> n
    end
  end

  @tag scenario: "coding-loop/FR-10312/S1"
  test "a finish red the base already has passes once the base ran, and keeps the base's red item open",
       %{dir: dir} do
    root = fixture(dir)
    base = Git.run!(root, ["rev-parse", "main"])

    {{:ok, _outcome, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
        review: [verdict("pass")],
        check: gate(:infinity),
        base_check: red_base()
      )

    assert events(loop, "repair") == []
    assert [%{data: %{"inherited_red" => ["lint.comments"]}} | _] = events(loop, "inherited_red")
    assert base_runs() == 1

    open = for i <- Lagrange.Loop.Inbox.items(root), is_nil(i.closed_at), do: i.key
    assert ("red:" <> base) in open
    refute "finish:c:finish_gate" in open
  end

  @tag scenario: "coding-loop/FR-10312/S2"
  test "a red the base does not have is the change's to repair", %{dir: dir} do
    root = fixture(dir)

    {{:ok, _outcome, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/f.ex" => "f"}}],
        review: [verdict("pass")],
        check: gate(1)
      )

    assert events(loop, "inherited_red") == []
    assert events(loop, "repair") != []
  end

  @tag scenario: "coding-loop/FR-10313/S1"
  test "the base's recorded verdict from another change's run is read and the base is not run",
       %{dir: dir} do
    root = fixture(dir)
    tree = Git.run!(root, ["rev-parse", "main^{tree}"])

    Ash.create!(
      Lagrange.Loop.Store.Event,
      %{
        repo_root: root,
        change: "other",
        kind: "gate_run",
        data: %{
          "gate" => "prepush",
          "tree" => tree,
          "outcome" => "red_agent",
          "failing" => ["lint.comments"]
        }
      },
      action: :record
    )

    {{:ok, _outcome, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
        review: [verdict("pass")],
        check: gate(:infinity),
        base_check: red_base()
      )

    assert [_ | _] = events(loop, "inherited_red")
    assert base_runs() == 0
  end

  @tag scenario: "coding-loop/FR-10312/S3"
  test "failures are the failed tests and the steps that named none, and a subset is shared" do
    for {failing, tests, base, shared} <- [
          {["affected", "credo"], [%{"test" => "a_test.exs:3"}], ["credo", "test:a_test.exs:3"],
           ["credo", "test:a_test.exs:3"]},
          {["affected"], [], ["affected"], ["affected"]},
          {["credo"], [%{"test" => "b_test.exs:9"}], ["credo", "test:a_test.exs:3"], nil},
          {[], [], ["credo"], nil}
        ] do
      assert InheritedRed.shared(InheritedRed.failures(failing, tests), base) == shared
    end
  end
end
