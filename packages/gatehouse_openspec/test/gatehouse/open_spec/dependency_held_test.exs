defmodule Gatehouse.OpenSpec.DependencyHeldTest do
  # protects: an unmet dependency holds only the dependent's tasks that touch what it writes (verification/FR-9123)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture, only: [put: 3, config: 2]

  alias Gatehouse.OpenSpec.{Chains, Ready, Roadmap}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp open(root, id, yaml, tasks) do
    put(root, "openspec/changes/#{id}/.openspec.yaml", yaml)
    put(root, "openspec/changes/#{id}/tasks.md", tasks)
  end

  defp row(root, id), do: Enum.find(Roadmap.build(root).changes, &(&1.id == id))

  setup %{tmp_dir: root} do
    config(root, [])

    open(
      root,
      "A",
      "status: approved\n",
      "- [x] 1.1 Ledger in `lib/a/ledger.ex`\n- [ ] 1.2 Add `App.Ledger.post/2` in `lib/a/post.ex`\n"
    )

    :ok
  end

  @tag scenario: "verification/FR-9123/S1"
  test "verification/FR-9123/S1 a task that touches nothing the dependency writes is free",
       %{tmp_dir: root} do
    open(root, "B", "status: approved\ndepends_on: [A]\n", """
    - [ ] 1.1 Edit `lib/b/form.ex`
    - [ ] 1.2 Call it from `lib/a/post.ex`
    - [ ] 1.3 Use `App.Ledger` in `lib/b/use.ex`
    - [ ] 1.4 Wire `lib/a/` into `lib/b/wire.ex`
    - [ ] 1.5 Read what A builds
    - [ ] 1.6 Cite change A in `lib/b/cite.ex`
    """)

    assert %{unmet_dependencies: ["A"], free: ["1.1"], held: held} = row(root, "B")
    assert Map.keys(held) == ["1.2", "1.3", "1.4", "1.5", "1.6"]
    assert %{"1.2" => [{"A", "has not landed"}]} = Ready.held(root, "B")
  end

  @tag scenario: "verification/FR-9123/S2"
  test "verification/FR-9123/S2 a dependency whose open task names no path holds every task",
       %{tmp_dir: root} do
    open(root, "C", "status: approved\n", "- [ ] 1.1 Something unnamed\n")
    open(root, "D", "status: approved\ndepends_on: [C]\n", "- [ ] 1.1 Edit `lib/d/x.ex`\n")

    assert %{free: [], held: %{"1.1" => ["C"]}} = row(root, "D")
  end

  @tag scenario: "verification/FR-9123/S3"
  test "verification/FR-9123/S3 a change with a free task is not counted waiting",
       %{tmp_dir: root} do
    open(root, "B", "status: approved\ndepends_on: [A]\n", "- [ ] 1.1 Edit `lib/b/form.ex`\n")

    open(
      root,
      "E",
      "status: approved\ndepends_on: [A]\n",
      "- [ ] 1.1 Edit `lib/a/post.ex`\n"
    )

    f = Chains.figures(Roadmap.build(root), :met)

    assert %{waiting_changes: ["E"], waiting_share: 33, unmet_edges: 2, holding_edges: 1} = f
    assert %{held_tasks: 1, dependent_tasks: 2} = f
    assert Chains.render(f) =~ "unmet edges: 2, 1 holding a task; tasks held: 1 of 2"
  end

  # The RESHER shape of 2026-12-06: most changes wait on one chain while
  # most of their tasks touch other files. Before this rule every change
  # with an unmet dependency counted waiting.
  @tag scenario: "verification/FR-9123/S3"
  test "verification/FR-9123/S3 a chain of mostly disjoint changes", %{tmp_dir: root} do
    open(root, "c01", "status: approved\n", "- [ ] 1.1 Base in `lib/r/base.ex`\n")

    for n <- 2..10 do
      id = "c" <> String.pad_leading("#{n}", 2, "0")
      prev = "c" <> String.pad_leading("#{n - 1}", 2, "0")

      tasks =
        if rem(n, 3) == 0,
          do: "- [ ] 1.1 Extend `lib/r/c#{n - 1}.ex` into `lib/r/c#{n}.ex`\n",
          else: "- [ ] 1.1 Form in `lib/r/form#{n}.ex`\n- [ ] 1.2 Add `lib/r/c#{n}.ex`\n"

      open(root, id, "status: approved\ndepends_on: [#{prev}]\n", tasks)
    end

    f = Chains.figures(Roadmap.build(root), :met)
    before = round(f.unmet_edges * 100 / f.open)

    assert {f.open, before, f.waiting_share} == {11, 82, 27}
    assert f.waiting_changes == ["c03", "c06", "c09"]
    assert {f.holding_edges, f.held_tasks, f.dependent_tasks} == {3, 3, 15}
  end

  test "verification/FR-9123 an open task that writes no behaviour holds nothing", %{
    tmp_dir: root
  } do
    dependent = "- [ ] 1.1 Edit `lib/d/x.ex`\n- [ ] 1.2 Extend `lib/c/y.ex` by change C\n"
    open(root, "D", "status: approved\ndepends_on: [C]\n", dependent)
    built = "- [x] 1.1 Build `lib/c/y.ex`\n"

    for tail <- [
          "- [ ] 2.1 Run the gates {no-behavior: gates}\n",
          "- [ ] 2.1 Замер {нет поведения: замер}\n",
          "- [ ] 2.1 {person: person/001-sign.md} Sign\n",
          "- [ ] 2.1 {later: reconcile - scope cut} Compare\n",
          ""
        ] do
      open(root, "C", "status: approved\n", built <> tail)

      assert %{state: :startable, unmet_dependencies: [], held: held, free: ["1.1", "1.2"]} =
               row(root, "D")

      assert held == %{}
    end
  end

  test "verification/FR-9123 a marker with no reason, a quoted one or no plan still holds",
       %{tmp_dir: root} do
    open(root, "D", "status: approved\ndepends_on: [C]\n", "- [ ] 1.1 Edit `lib/d/x.ex`\n")

    for tasks <- [
          "- [ ] 1.1 Gates {no-behavior: }\n",
          "- [ ] 1.1 Read `{no-behavior: gates}` markers\n",
          "- [~] 1.1 Something unnamed\n",
          ""
        ] do
      open(root, "C", "status: approved\n", tasks)
      assert %{free: [], held: %{"1.1" => ["C"]}} = row(root, "D")
    end
  end

  test "verification/FR-9123 a cited requirement open in a behaviour task holds beside a tail",
       %{tmp_dir: root} do
    put(
      root,
      "openspec/changes/C/specs/fixture-shop/spec.md",
      "## ADDED Requirements\n\n### Requirement: `fixture-shop/FR-001` - a ledger\n\n### Requirement: `fixture-shop/FR-002` - a report\n"
    )

    open(root, "C", "status: approved\n", """
    - [ ] 1.1 Ledger `fixture-shop/FR-001` in `lib/c/ledger.ex`
    - [x] 1.2 Report `fixture-shop/FR-002` in `lib/c/report.ex`
    - [ ] 2.1 Gates of `fixture-shop/FR-001` and `fixture-shop/FR-002` {no-behavior: gates}
    """)

    open(root, "D", "status: approved\ndepends_on: [C]\n", """
    - [ ] 1.1 Read `fixture-shop/FR-001` in `lib/d/x.ex`
    - [ ] 1.2 Edit `lib/d/y.ex`
    """)

    open(
      root,
      "E",
      "status: approved\ndepends_on: [C]\n",
      "- [ ] 1.1 `fixture-shop/FR-002` in `lib/e.ex`\n"
    )

    assert %{free: ["1.2"], held: %{"1.1" => ["C"]}, waiting_reasons: %{"C" => why}} =
             row(root, "D")

    assert why =~ "`fixture-shop/FR-001`, open in task 1.1"
    refute why =~ "2.1"
    assert %{state: :startable} = row(root, "E")
  end

  test "verification/FR-9123 a requirement only an open gates task names has not landed",
       %{tmp_dir: root} do
    put(
      root,
      "openspec/changes/C/specs/fixture-shop/spec.md",
      "## ADDED Requirements\n\n### Requirement: `fixture-shop/FR-001` - a ledger\n"
    )

    open(root, "C", "status: approved\n", """
    - [ ] 1.1 The ledger in `lib/c/ledger.ex`
    - [ ] 2.1 Gates of `fixture-shop/FR-001` {no-behavior: gates}
    """)

    open(
      root,
      "D",
      "status: approved\ndepends_on: [C]\n",
      "- [ ] 1.1 `fixture-shop/FR-001` in `lib/d.ex`\n"
    )

    assert %{free: [], held: %{"1.1" => ["C"]}} = row(root, "D")
  end

  # The heads of the RESHER chains of 2026-12-24, by shape: gates with and
  # without a path, a deferred task, an audit, and one real task left (`till`).
  # Before the tail rule 4 of these 9 approved changes had a free task.
  test "verification/FR-9123 changes behind a tail have a free task", %{tmp_dir: root} do
    built = "- [x] 1.1 Build it in `lib/r/built.ex`\n"
    gates = "- [ ] 7.2 `mix precommit` {нет поведения: шлюзы}\n"

    for {id, deps, tasks} <- [
          {"stock", "", built <> gates},
          {"kits", "", built <> "- [ ] 9.1 {later: reconcile - v3} Compare\n" <> gates},
          {"debts", "",
           built <> "- [ ] 9.1 Lint `openspec/changes/debts` {no-behavior: gates}\n"},
          {"till", "", "- [ ] 8.5 Browser path `test/till_test.exs`\n" <> gates},
          {"clusters", "till", "- [ ] 2.1 Bounds in `lib/r/bounds.ex`\n"},
          {"close", "clusters, stock", "- [ ] 4.1 Steps in `lib/r/close.ex`\n"},
          {"orders", "stock", "- [ ] 3.1 Scheme in `lib/r/scheme.ex`\n"},
          {"taxes", "kits, debts", "- [ ] 1.1 Book in `lib/r/book.ex`\n"},
          {"receipts", "till", "- [ ] 1.1 Extend `test/till_test.exs`\n"}
        ],
        do: open(root, id, "status: approved\ndepends_on: [#{deps}]\n", tasks)

    f = Chains.figures(Roadmap.build(root), :met)

    assert f.waiting_changes == ["receipts"]
    assert ~w(clusters close orders taxes) -- f.runnable == []
    assert Chains.render(f) =~ "approved changes with a free task: #{length(f.runnable)}\n"
  end
end
