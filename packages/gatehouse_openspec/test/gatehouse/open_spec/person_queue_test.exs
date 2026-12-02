defmodule Gatehouse.OpenSpec.PersonQueueTest do
  # protects: the person's items are derived from the repository, each with a stable id, and drop out once answered (verification/FR-1065 to FR-1068)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.PersonQueue

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @ns "orphan"
  @today ~D[2026-11-05]

  @proposal """
  ## Why

  A person names the work to start, and the reason is long enough to read.

  ## What Changes

  - One thing changes.
  """

  @scr """
  # SCR-001: a requirement cannot be met

  Recommended: accept the proposed text.

  ## Trigger
  """

  defp setup_root(root, extra \\ []) do
    git_init(root)

    put(
      root,
      ".gatehouse.exs",
      inspect(
        [extensions: [Gatehouse.OpenSpec], openspec: [trees: ["lib"]]] ++ extra,
        limit: :infinity
      )
    )

    put(root, "openspec/changes/.keep", "")
  end

  defp items(root, opts \\ []), do: PersonQueue.items(root, Keyword.put_new(opts, :today, @today))

  defp anchors(root, opts \\ []), do: root |> items(opts) |> Enum.map(&{&1.type, &1.anchor})

  @tag scenario: "verification/FR-1065/S1"
  test "a critical draft is an approve item naming its reason and command", %{tmp_dir: root} do
    setup_root(root)
    change(root, "risky", %{"proposal.md" => @proposal})
    put(root, "openspec/changes/risky/.openspec.yaml", "status: draft\nblast_radius: critical\n")
    commit(root, "tree")

    assert [item] = items(root)
    assert item.type == "approve"
    assert item.anchor == "openspec/changes/risky"
    assert item.reason =~ "blast_radius: critical"
    assert item.command == "mix gatehouse.openspec.approve risky --commit"
  end

  @tag scenario: "verification/FR-1065/S2"
  test "a draft the orchestrator may approve is not listed", %{tmp_dir: root} do
    setup_root(root)
    change(root, "plain", %{"proposal.md" => @proposal})
    put(root, "openspec/changes/plain/.openspec.yaml", "status: draft\nblast_radius: contained\n")
    commit(root, "tree")

    assert items(root) == []
  end

  @tag scenario: "verification/FR-1065/S3"
  test "ids hold across runs and the JSON carries every field", %{tmp_dir: root} do
    setup_root(root)
    change(root, "a", %{"scr/001-x.md" => @scr})
    commit(root, "tree")

    [first] = items(root)
    [again] = items(root)
    assert first.id == again.id
    assert first.id =~ ~r/\A[0-9a-f]{8}\z/

    [decoded] =
      root |> items() |> PersonQueue.Render.render(:json) |> JSON.decode!() |> Map.fetch!("items")

    assert Map.keys(decoded) |> Enum.sort() ==
             ~w(anchor blast_radius branches command covers due id reason recommendation type)

    assert decoded["id"] == first.id

    change(root, "b", %{"scr/001-x.md" => @scr})
    ids = root |> items() |> Enum.map(& &1.id)
    assert length(Enum.uniq(ids)) == 2
  end

  @tag scenario: "verification/FR-1066/S1"
  test "an open SCR carries its recommendation and a decision command", %{tmp_dir: root} do
    setup_root(root)
    change(root, "a", %{"scr/001-x.md" => @scr <> "Due: 2027-02-05\n"})
    commit(root, "tree")

    assert [item] = items(root)
    assert item.type == "scr"
    assert item.reason == "SCR-001: a requirement cannot be met"
    assert item.recommendation == "accept the proposed text."
    assert item.due == "2027-02-05"
    assert item.command == "mix gatehouse.needs_person --accept openspec/changes/a/scr/001-x.md"
  end

  @tag scenario: "verification/FR-1121/S5"
  test "answering an SCR through the queue sets its status and writes the decision", %{
    tmp_dir: root
  } do
    setup_root(root)
    path = "openspec/changes/a/scr/001-x.md"

    change(root, "a", %{
      "scr/001-x.md" => String.replace(@scr, "met\n\n", "met\n\nStatus: proposed\n\n")
    })

    commit(root, "tree")

    assert [item] = items(root)
    assert item.command == "mix gatehouse.needs_person --accept #{path}"

    ["mix", "gatehouse.needs_person" | args] = String.split(item.command)
    Mix.Tasks.Gatehouse.NeedsPerson.output(root, args, today: @today)
    text = File.read!(Path.join(root, path))

    assert Gatehouse.OpenSpec.ScrStatus.status(text) == {:ok, "accepted"}

    assert Gatehouse.OpenSpec.ScrStatus.decision(text) == %{
             "By" => "person",
             "Date" => Date.to_iso8601(@today),
             "Rationale" => "as recommended"
           }

    assert Gatehouse.OpenSpec.ScrStatus.problems(text) == []
    assert items(root) == []
  end

  @tag scenario: "verification/FR-1066/S2"
  test "an SCR with a decision line drops out", %{tmp_dir: root} do
    setup_root(root)

    change(root, "a", %{
      "scr/001-x.md" => @scr <> "Decision: accepted as recommended, 2026-11-05\n",
      "scr/002-y.md" => "# SCR-002: y\n\nStatus: accepted by the person, 2026-11-05.\n",
      "scr/003-z.md" => "# SCR-003: z\n\nStatus: open.\n"
    })

    commit(root, "tree")

    assert anchors(root) == [{"scr", "openspec/changes/a/scr/003-z.md"}]
  end

  @tag scenario: "verification/FR-1066/S3"
  test "a Covers line folds the covered items into the covering one", %{tmp_dir: root} do
    setup_root(root)

    change(root, "a", %{
      "tasks.md" => "## 1. Work\n\n- [ ] 1.1 (attended) Translate the examples\n",
      "scr/001-x.md" => @scr <> "Covers: openspec/changes/a/tasks.md#1.1\n"
    })

    commit(root, "tree")

    assert [item] = items(root)
    assert item.anchor == "openspec/changes/a/scr/001-x.md"
    assert item.type == "external-action"
    assert item.recommendation == "accept the proposed text."
    assert [_covered] = item.covers
  end

  @tag scenario: "verification/FR-1067/S1"
  test "unticked attended tasks are listed by kind; ticked ones are not", %{tmp_dir: root} do
    setup_root(root)

    change(root, "a", %{
      "tasks.md" => """
      ## 1. Work

      - [ ] 1.1 (attended) A person adds a line to `.gatehouse.exs`
        Recommended: add it now.
      - [x] 1.2 (attended) Already done
        Recommended: ignored.
      - [ ] 1.3 Attended (person): file the upstream issue
      - [ ] 1.4 Write the code
      - [ ] 1.5 {person: answer `scr/001-x.md`}

      ## 2. Products (attended)

      - [ ] 2.1 Run the upgrade in each product
      """,
      "scr/001-x.md" => @scr
    })

    commit(root, "tree")

    assert anchors(root) == [
             {"scr", "openspec/changes/a/scr/001-x.md"},
             {"protected-edit", "openspec/changes/a/tasks.md#1.1"},
             {"external-action", "openspec/changes/a/tasks.md#1.3"},
             {"external-action", "openspec/changes/a/tasks.md#2.1"}
           ]

    assert Enum.find(items(root), &(&1.anchor =~ "#1.1")).recommendation == "add it now."
  end

  @tag scenario: "verification/FR-1110/S1"
  test "tasks that need the signed-in CLI are machine items listed together", %{tmp_dir: root} do
    setup_root(root)

    change(root, "a", %{
      "tasks.md" => "## 1. Work\n\n- [ ] 1.1 (attended) Run `mix test.live` against the CLI\n"
    })

    change(root, "b", %{
      "tasks.md" => """
      ## 1. Work

      - [ ] 1.1 {person: machine} Record the doctor's output signed out and signed in
      - [ ] 1.2 (attended) A person files the upstream issue
      """
    })

    commit(root, "tree")

    assert anchors(root) == [
             {"machine", "openspec/changes/a/tasks.md#1.1"},
             {"machine", "openspec/changes/b/tasks.md#1.1"},
             {"external-action", "openspec/changes/b/tasks.md#1.2"}
           ]

    machines = Enum.filter(items(root), &(&1.type == "machine"))
    assert Enum.all?(machines, &(&1.command == "mix lagrange.loop doctor"))
    assert Enum.map(machines, & &1.reason) |> Enum.all?(&(&1 =~ ~r/^[ab] 1\.1: /))
    assert PersonQueue.machine(root, "a") == ["1.1"]
    assert PersonQueue.machine(root, "b") == ["1.1"]
  end

  @tag scenario: "verification/FR-1067/S2"
  test "a waiting patch is listed until it is applied", %{tmp_dir: root} do
    setup_root(root)
    put(root, "guarded.txt", "one\n")
    commit(root, "base")
    put(root, "guarded.txt", "two\n")
    {diff, _} = System.cmd("git", ~w(diff guarded.txt), cd: root)
    git(root, ~w(checkout -- guarded.txt))
    change(root, "a", %{"patches/guarded.patch" => "Recommended: apply it.\n\n" <> diff})
    commit(root, "tree")

    assert [item] = items(root)
    assert item.type == "protected-edit"
    assert item.recommendation == "apply it."
    assert item.command == "git apply openspec/changes/a/patches/guarded.patch"

    git(root, ~w(apply openspec/changes/a/patches/guarded.patch))
    assert items(root) == []
  end

  @tag scenario: "verification/FR-1068/S1"
  test "a namespace cited with ids no spec holds is an ownership item", %{tmp_dir: root} do
    setup_root(root)
    put(root, "lib/a.ex", "# cites #{@ns}/FR-7 and #{@ns}/FR-8\n")
    commit(root, "tree")

    assert [item] = items(root)
    assert item.type == "ownership"
    assert item.anchor == "cited##{@ns}"
    assert item.reason =~ "2 citations of 2 #{@ns} ids"
  end

  @tag scenario: "verification/FR-1068/S2"
  test "debt rows ending within the window form one deadline item per file", %{tmp_dir: root} do
    setup_root(root,
      bookkeeping: [ratchets: [{["ops/debt.tsv"], owner: "@p", debt: true}]]
    )

    put(root, "ops/debt.tsv", """
    # rows
    a\t1  # owner: @p until: 2027-01-18
    b\t1  # owner: @p until: 2027-01-30
    c\t1  # owner: @p until: 2027-06-01
    """)

    commit(root, "tree")

    assert [item] = items(root)
    assert item.type == "deadline"
    assert item.anchor == "ops/debt.tsv"
    assert item.due == "2027-01-18"
    assert item.reason == "2 debt rows of @p end 2027-01-18..2027-01-30"
    assert items(root, within: 30) == []
  end

  @tag scenario: "verification/FR-1118/S5"
  test "a ticked task keeps its person file's item open until the file is done", %{
    tmp_dir: root
  } do
    setup_root(root)

    action = """
    Recommended: rotate it before the release
    Blast-radius: coupled
    Command: ops/rotate-deploy-key

    # Rotate the deploy key
    """

    change(root, "a", %{
      "tasks.md" => """
      ## 1. Work

      - [x] 1.1 Rotate the deploy key on the host
        {person: person/003-rotate-key.md}
      """,
      "person/003-rotate-key.md" => action
    })

    commit(root, "tree")

    assert [item] = items(root)
    assert item.type == "external-action"
    assert item.anchor == "openspec/changes/a/person/003-rotate-key.md"
    assert item.command == "ops/rotate-deploy-key"
    assert item.recommendation == "rotate it before the release"
    assert item.reason == "Rotate the deploy key on the host"

    put(root, "openspec/changes/a/person/003-rotate-key.md", action <> "\nDone: owner\n")
    assert [_still_open] = items(root)

    put(
      root,
      "openspec/changes/a/person/003-rotate-key.md",
      action <> "\nDone: 2026-11-07 owner\n"
    )

    assert items(root) == []
  end
end
