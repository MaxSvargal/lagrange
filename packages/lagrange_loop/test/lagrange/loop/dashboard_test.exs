defmodule Lagrange.Loop.DashboardTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Dashboard, HostProfile, Orchestrator}
  alias Lagrange.Loop.Store.{Loop, TaskRun}

  @sections ~w(host situation waiting metrics observations proposals in_work)

  defp draft(created, evidence \\ "Evidence: lessons.tsv row 3"),
    do:
      %{
        meta: "status: draft\nstream: coding-loop\ncreated: #{created}\n",
        files: %{}
      }
      |> Map.put(:evidence, evidence)

  defp fixture(dir, drafts) do
    changes =
      Map.new(drafts, fn {name, d} -> {name, Map.take(d, [:meta])} end)
      |> Map.put("c", %{tasks: tasks(["1.1 One"]), meta: "status: approved\n"})

    root = repo!(dir, changes)

    for {name, d} <- drafts,
        do:
          File.write!(
            Path.join([root, "openspec/changes", name, "proposal.md"]),
            "# #{name}\n\n#{d.evidence}\n"
          )

    loop =
      Ash.create!(Loop, %{repo_root: root, changes: ["c"], base: "main", kind: "plan"},
        action: :start
      )

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: "plan/c/x"},
        action: :start
      )

    Ash.update!(run, %{ask: "which currency does the shop show?"}, action: :park)

    verdicts = Path.join(dir, "verdicts.jsonl")

    File.write!(
      verdicts,
      JSON.encode!(%{"id" => "v-1", "verdict" => "red", "change" => "c"}) <> "\n"
    )

    {:ok, profile} = HostProfile.load(root, %{"HOME" => dir})
    {root, profile, verdicts}
  end

  defp section(sections, name), do: Enum.find(sections, &(&1["section"] == name))

  defp db(root),
    do: {length(Ash.read!(Loop)), length(Ash.read!(TaskRun)), Orchestrator.list(root)}

  @tag scenario: "coding-loop/FR-407/S1"
  test "the sections come in order with their sources", %{dir: dir} do
    {root, profile, verdicts} = fixture(dir, %{"add-a-thing" => draft("2026-11-20")})

    sections = Dashboard.build(root, profile, verdicts: verdicts, friction: fn -> "" end)

    assert Enum.map(sections, & &1["section"]) == @sections

    for s <- sections do
      assert s["source"] != nil and s["as_of"] != nil
      refute inspect(s["data"]) =~ "unavailable", "#{s["section"]}: #{inspect(s["data"])}"
    end

    assert inspect(section(sections, "waiting")["data"]) =~ "which currency"

    assert [%{"change" => "add-a-thing", "evidence" => "Evidence: " <> _}] =
             section(sections, "proposals")["data"]

    assert [%{"id" => "v-1"}] = section(sections, "observations")["data"]["verdicts"]
    assert inspect(section(sections, "in_work")["data"]["runs"]) =~ "c"
  end

  @tag scenario: "coding-loop/FR-407/S2"
  test "a failing source is named, not filled", %{dir: dir} do
    {root, profile, verdicts} = fixture(dir, %{"add-a-thing" => draft("2026-11-20")})
    fail = fn -> raise "friction ledger unreadable: eacces\nsecond line" end

    observations =
      root
      |> Dashboard.build(profile, verdicts: verdicts, friction: fail)
      |> section("observations")

    assert observations["data"]["friction"] == %{
             "unavailable" => "friction ledger unreadable: eacces"
           }

    assert [%{"id" => "v-1"}] = observations["data"]["verdicts"]
  end

  @tag scenario: "coding-loop/FR-407/S3"
  test "the picture keeps its cap", %{dir: dir} do
    drafts =
      for n <- 1..500,
          into: %{},
          do: {"draft-#{String.pad_leading("#{n}", 3, "0")}", draft(Date.add(~D[2025-01-01], n))}

    {root, profile, verdicts} = fixture(dir, drafts)
    before = db(root)

    sections = Dashboard.build(root, profile, verdicts: verdicts, friction: fn -> "" end)
    proposals = section(sections, "proposals")

    assert byte_size(JSON.encode!(sections)) < 24_000
    assert proposals["cut"] > 0
    assert length(proposals["data"]) + proposals["cut"] == 500
    assert hd(proposals["data"])["change"] == "draft-500"
    assert db(root) == before
  end
end
