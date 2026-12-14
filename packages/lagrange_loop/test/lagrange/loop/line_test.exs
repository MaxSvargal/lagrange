# protects: coding-loop/FR-038 small changes in one package run as a line in one worktree, each on its own branch
defmodule Lagrange.Loop.LineTest do
  use Lagrange.Loop.Case, async: true

  @config "[line_tasks: 12, models: [coder: \"opus\", fallback: \"sonnet\"]]"

  defp small(change, n, meta \\ "status: approved\n") do
    lines = for i <- 1..n, do: "1.#{i} Edit `lib/#{change}#{i}.ex` {tokens: 1000}"
    planned(meta, %{tasks: tasks(lines), contract: contract_of([], ["stock"])})
  end

  defp edits(change, n), do: for(i <- 1..n, do: %{write: %{"lib/#{change}#{i}.ex" => "ok"}})

  defp branch(loop, change), do: "loop/#{change}/#{String.slice(loop.id, 0, 8)}"

  defp ancestor?(root, a, b),
    do: match?({:ok, _}, Lagrange.Loop.Git.run(root, ["merge-base", "--is-ancestor", a, b]))

  test "coding-loop/FR-038/S1 two small changes in one app run as a line on their own branches",
       %{dir: dir} do
    root = repo!(dir, %{"c" => small("c", 3), "d" => small("d", 4)}, config: @config)

    assert tick(root).start == [["c", "d"]]
    # The run is the tick's loop: a change has one live loop (`coding-loop/FR-293`).
    assert_received {:started, "code", ["c", "d"], started}

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c", "d"], edits("c", 3) ++ edits("d", 4), Keyword.take(started, [:loop]))

    assert [_one] = events(loop, "loop_started")
    assert length(subjects(root, branch(loop, "c"))) == 3
    assert length(subjects(root, branch(loop, "d"))) == 4
    refute ancestor?(root, branch(loop, "c"), branch(loop, "d"))
    gates = events(loop, "finish_gate")
    assert Enum.map(gates, & &1.change) == ["c", "d"]
    assert Enum.all?(gates, & &1.data["passed"])
  end

  test "coding-loop/FR-038/S2 a dependent's branch starts from its dependency's", %{dir: dir} do
    root =
      repo!(
        dir,
        %{"c" => small("c", 2), "d" => small("d", 2, "status: approved\ndepends_on: [c]\n")},
        config: @config
      )

    assert tick(root).start == [["c", "d"]]
    # The run is the tick's loop: a change has one live loop (`coding-loop/FR-293`).
    assert_received {:started, "code", ["c", "d"], started}

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c", "d"], edits("c", 2) ++ edits("d", 2),
        depends: %{"d" => ["c"]},
        loop: started[:loop]
      )

    [first | _] = Lagrange.Loop.Stand.ScriptedAgent.requests(script)
    assert first.prompt =~ "lib/c1.ex"
    assert ancestor?(root, branch(loop, "c"), branch(loop, "d"))
    assert [%{change: "d"}] = events(loop, "branch_cut")
    assert subjects(root, branch(loop, "d"), branch(loop, "c")) |> length() == 2
  end

  test "coding-loop/FR-038/S3 a park holds only its change's dependents", %{dir: dir} do
    root =
      repo!(
        dir,
        %{
          "c" => small("c", 1),
          "d" => small("d", 1, "status: approved\ndepends_on: [c]\n"),
          "e" => small("e", 1)
        },
        config: @config
      )

    assert tick(root).start == [["c", "d", "e"]]
    # The run is the tick's loop: a change has one live loop (`coding-loop/FR-293`).
    assert_received {:started, "code", ["c", "d", "e"], started}

    park = %{write: %{"lib/c1.ex" => "ok", "openspec/changes/c/scr/001-x.md" => "why"}}

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c", "d", "e"], [park | edits("e", 1)],
        depends: %{"d" => ["c"]},
        loop: started[:loop]
      )

    assert [%{change: "d"}] = events(loop, "held")
    assert [%{change: "e"}] = events(loop, "finish_gate")
    assert length(subjects(root, branch(loop, "e"))) == 1
    assert subjects(root, branch(loop, "d")) == []
  end

  test "a dependent starts on its dependency's queued head, before it lands", %{dir: dir} do
    root =
      repo!(
        dir,
        %{
          "c" => small("c", 1, "status: draft\n"),
          "d" =>
            planned("status: approved\ndepends_on: [c]\n", %{
              tasks: tasks(["1.1 Extend `lib/c1.ex` {tokens: 1000}"]),
              contract: contract_of([], ["stock"])
            })
        },
        config: @config
      )

    assert tick(root).start == []

    Lagrange.Loop.Git.run!(root, ["branch", "lane/c"])

    {:ok, %{"head" => head}} =
      Gatehouse.OpenSpec.Land.enqueue(root, "lane/c", change: "c", lane: root)

    assert tick(root).start == [["d"]]
    assert_received {:started, "code", ["d"], started}
    assert started[:from] == %{"d" => head}
  end
end
