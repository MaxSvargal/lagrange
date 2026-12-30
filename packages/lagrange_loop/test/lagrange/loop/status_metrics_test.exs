defmodule Lagrange.Loop.StatusMetricsTest do
  # protects: status shows the cost per closed task and per session, and
  # names the restart and batching removal rules from their figures.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Status

  defp ev(kind, data, session \\ nil),
    do: %{
      kind: kind,
      change: "c",
      loop_id: "l",
      data: if(session, do: Map.put(data, "session", session), else: data)
    }

  @tag scenario: "coding-loop/FR-034/S1"
  test "tokens per closed task with their split and the cost", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two"])}})

    {{:ok, :converged, _}, _} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "a"}, calls: [29_900], cost: 0.3},
        %{write: %{"lib/b.ex" => "b"}, calls: [49_900], cost: 0.5}
      ])

    assert Status.report(root) =~
             "2 closed, 40000 tokens (input 39900, cache-creation 0, cache-read 0, output 100), $0.4"
  end

  # guards: coding-loop/FR-034 a turn that ended before its edits were counted leaves `edited` empty.
  test "a turn with no edit figure leaves the metrics readable" do
    turn = fn edited, n -> ev("turn", %{"edited" => edited, "before_first_edit" => n}, "s") end
    text = Status.format([], [], Status.metrics([turn.(nil, 5), turn.(true, 7)]))
    assert text =~ "ramp-up 12 re-read"
  end

  @tag scenario: "coding-loop/FR-034/S2"
  test "one of ten restarts converged names the restart rule" do
    events =
      for i <- 1..20, reduce: [] do
        acc ->
          task = "1.#{i}"
          restart = if i <= 10, do: [ev("restart", %{"task" => task})], else: []

          acc ++
            restart ++
            [
              ev(
                "closed",
                %{"task" => task, "restarted" => i == 1, "first_pass" => false},
                "s#{i}"
              )
            ]
      end

    text = Status.format([], [], Status.metrics(events))
    assert text =~ "restart rarely pays: 1 of 10 restarts converged"
  end

  @tag scenario: "coding-loop/FR-034/S3"
  test "a batch spends less ramp-up per closed task than a session per task", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two", "1.3 Three"])}},
        config: "[batch_tasks: 1]"
      )

    fresh = fn f ->
      %{write: %{"lib/#{f}.ex" => f}, calls: [{24_000, ["Read"]}, {30_000, ["Edit"]}], output: 0}
    end

    same = fn f -> %{write: %{"lib/#{f}.ex" => f}, calls: [{30_000, ["Edit"]}], output: 0} end
    {{:ok, :converged, one}, _} = run_loop(root, ["c"], Enum.map(~w(a b c), fresh))

    File.write!(
      Path.join(root, ".gatehouse.exs"),
      "[extensions: [Lagrange.Loop.Config], loop: [batch_tasks: 6]]
"
    )

    git!(root, ["commit", "-qam", "batch 6"])
    {{:ok, :converged, six}, _} = run_loop(root, ["c"], [fresh.("a"), same.("b"), same.("c")])

    text = Status.report(root)

    assert text =~
             ~r/c \(loop #{String.slice(one.id, 0, 8)}\): 3 closed, 54000 tokens.*ramp-up 24000/

    assert text =~
             ~r/c \(loop #{String.slice(six.id, 0, 8)}\): 3 closed, 38000 tokens.*ramp-up 8000/
  end

  @tag scenario: "coding-loop/FR-034/S4"
  test "figures per tier name each coder model and radius once", %{dir: dir} do
    config =
      ~s([models: [coder: [contained: "m1", coupled: "m2", critical: "m2"], fallback: "m3"]])

    changes = %{
      "c" => %{tasks: tasks(["1.1 One"]), radius: "contained"},
      "d" => %{tasks: tasks(["1.1 One"]), radius: "critical"}
    }

    root = repo!(dir, changes, config: config)

    {{:ok, :converged, _}, _} =
      run_loop(root, ["c", "d"], [%{write: %{"lib/a.ex" => "a"}}, %{write: %{"lib/b.ex" => "b"}}])

    text = Status.report(root)
    lines = String.split(text, "\n")
    assert Enum.count(lines, &(&1 =~ "tier coder contained m1:")) == 1
    assert Enum.count(lines, &(&1 =~ "tier coder critical m2:")) == 1

    assert text =~
             ~r/tier coder contained m1: \$[\d.]+ per closed task, first-pass 100%, repair rounds 0.00, reviewer findings 0.00/
  end

  @tag scenario: "coding-loop/FR-034/S5"
  test "multi-task sessions dearer per closed task name the batching rule" do
    one =
      for i <- 1..6 do
        s = "one#{i}"

        [
          ev(
            "turn",
            %{"input" => 50_000, "output" => 0, "edited" => true, "usage_reported" => true},
            s
          ),
          ev("closed", %{"task" => "1.#{i}", "first_pass" => true}, s)
        ]
      end

    more =
      for i <- 1..6 do
        s = "more#{i}"

        [
          ev(
            "turn",
            %{"input" => 140_000, "output" => 0, "edited" => true, "usage_reported" => true},
            s
          ),
          ev("closed", %{"task" => "2.#{i}a", "first_pass" => true}, s),
          ev("closed", %{"task" => "2.#{i}b", "first_pass" => true}, s)
        ]
      end

    m = Status.metrics(List.flatten(one) ++ List.flatten(more))
    text = Status.format([], [], m)

    assert text =~
             "batching does not pay: 70000 tokens per closed task in multi-task sessions against 50000 in one-task sessions"
  end
end
