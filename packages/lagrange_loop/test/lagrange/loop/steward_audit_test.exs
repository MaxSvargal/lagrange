defmodule Lagrange.Loop.StewardAuditTest do
  use Lagrange.Loop.Case, async: false, reason: "changes the process working directory"

  import ExUnit.CaptureIO
  import Lagrange.Loop.Test.StewardCase

  alias Lagrange.Loop.Orchestrator
  alias Lagrange.Loop.Store.LedgerEntry

  @rerun [id: "rerun-red", action: :rerun, repo: "product", trigger: [row: "classified"]]

  setup %{dir: dir}, do: {:ok, steward_setup(dir)}

  @tag scenario: "coding-loop/FR-707/S1"
  test "the steward's start and result are ledger decisions of actor steward, and no file grows",
       ctx do
    policy!(ctx, [@rerun])
    commit = String.duplicate("b", 40)
    id = row!(ctx, %{"row" => "classified", "id" => "classified:c:r1", "commit" => commit})
    done = [rerun: {:ok, %{command: "fake rerun", result: "rerun done"}}]

    assert [{"rerun-red|" <> ^id, "rerun done"}] = pass(ctx, replies: done)

    assert [start, result] = Orchestrator.list(ctx.root, kind: "decision")
    assert start.data["what"] =~ "start rerun"
    assert result.data["what"] =~ "result rerun"

    for entry <- [start, result] do
      assert entry.data["actor"] == "steward"
      assert entry.data["repo"] == "product"
      assert entry.data["why"] == "trigger #{id}; policy entry rerun-red"
      assert entry.data["evidence"] =~ "Acted-By: steward"
    end

    refute File.exists?(ctx.log)
  end

  @tag scenario: "coding-loop/FR-707/S2"
  test "view decisions --repo holds one repository's rows with repo and actor columns",
       %{dir: dir} = ctx do
    at = ~U[2026-11-22 09:00:00.000000Z]

    for {root, actor, key} <- [
          {Path.join(dir, "lagrange"), "orchestrator", "p1"},
          {Path.join(dir, "lagrange"), "steward", "s1"},
          {Path.join(dir, "product"), "orchestrator", "q1"}
        ] do
      Ash.Seed.seed!(LedgerEntry, %{
        repo_root: root,
        kind: "decision",
        key: key,
        text: key,
        person: "ann",
        data: %{
          "what" => key,
          "why" => "y",
          "evidence" => ["a.ex"],
          "undo" => "none",
          "actor" => actor
        },
        inserted_at: at,
        updated_at: at
      })
    end

    out = Path.join(dir, "views/decisions.tsv")

    view = fn args ->
      File.cd!(ctx.root, fn ->
        capture_io(fn ->
          Mix.Tasks.Lagrange.Loop.run(["view", "decisions", "--out", out | args])
        end)
      end)
    end

    view.(["--repo", "lagrange"])
    [header, columns | rows] = out |> File.read!() |> String.split("\n", trim: true)
    assert header =~ "mix lagrange.loop view decisions"
    assert header =~ ~r/body [0-9a-f]{12}/
    assert columns == "date\tperson\trepo\tactor\twhat\twhy\tevidence\tundo\treversed-by"

    assert [["lagrange", "orchestrator", "p1"], ["lagrange", "steward", "s1"]] =
             Enum.map(rows, &(&1 |> String.split("\t") |> Enum.slice(2, 3)))

    view.(["--repo", "lagrange", "--actor", "steward"])
    assert [_, _, only] = out |> File.read!() |> String.split("\n", trim: true)
    assert only =~ "\ts1\t"
  end
end
