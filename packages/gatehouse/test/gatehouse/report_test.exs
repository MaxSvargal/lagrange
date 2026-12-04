defmodule Gatehouse.ReportTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Report

  @now ~U[2026-12-19 12:00:00Z]

  @tag subject: "verification/FR-079/S1"
  test "a silent precommit step is proposed for prepush with its runs and seconds" do
    rows = Report.rows([ledger("precommit", "format", 400, "ok", 60)])

    assert [%{step: "format", runs: runs, proposal: "demote to prepush"} = p] =
             Report.proposals(rows, %{}, @now)

    assert runs == length(Enum.filter(rows, &in_window?/1))

    assert Report.render([p], facts()) =~
             ~r/\| `format` \| precommit \| 0 \| #{runs} \| [\d.]+ \| demote to prepush/
  end

  @tag subject: "verification/FR-079/S2"
  test "a silent isolation step stays, naming the exemption" do
    rows = Report.rows([ledger("prepush", "tenancy_matrix", 200, "ok", 60)])

    assert [%{proposal: "stay", why: "guards isolation"}] =
             Report.proposals(rows, %{"tenancy_matrix" => :isolation}, @now)
  end

  @tag subject: "verification/FR-079/young"
  test "a step with three weeks of rows stays, and a step that caught stays" do
    rows =
      Report.rows([
        ledger("precommit", "new_check", 50, "ok", 21),
        ledger("prepush", "sobelow", 100, "ok", 60) <>
          ledger("prepush", "sobelow", 1, "failed", 3)
      ])

    proposals = Map.new(Report.proposals(rows, %{}, @now), &{&1.step, {&1.proposal, &1.why}})
    assert {"stay", "rows since " <> _} = proposals["new_check"]
    assert proposals["sobelow"] == {"stay", "1 catches"}
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "verification/FR-079/S3"
  test "the report gives the process and library shares of the window's commits", %{tmp_dir: root} do
    git!(root, ~w(init -q -b main))

    # One `git fast-import` writes the hundred commits: two hundred `git`
    # spawns did the same and outlasted the test's timeout on a loaded machine.
    commits =
      for {path, n} <- [
            {"openspec/specs/a.md", 20},
            {"ops/baselines/x.tsv", 6},
            {"packages/p/lib/p.ex", 33},
            {"apps/a/lib/a.ex", 41}
          ],
          i <- 1..n,
          do: {path, "#{i}"}

    stream = Path.join(root, ".git/history.fi")
    File.write!(stream, fast_import(commits, System.os_time(:second)))
    git!(root, ~w(fast-import --quiet), stream)

    shares =
      Report.shares(
        root,
        56,
        &String.starts_with?(&1, "ops/baselines/"),
        &String.starts_with?(&1, "packages/p/lib/")
      )

    assert shares == {26, 33, 100}
    assert Report.render([], facts(shares: shares)) =~ "26% process-only, 33% library"
  end

  @tag subject: "verification/FR-1184/S1"
  test "an agent's retries until a pass on another tree are one catch" do
    events =
      steps("precommit", "doc_links", "lane/a", [
        {"failed", "A"},
        {"failed", "A"},
        {"failed", "B"},
        {"ok", "C"}
      ])

    assert [%{step: "doc_links", catches: 1, flakes: 0, open: 0}] =
             Report.proposals(Report.rows([], events), %{}, @now)
  end

  @tag subject: "verification/FR-1184/S2"
  test "a pass on the failed tree is a flake, proposed for a fix" do
    events = steps("prepush", "deps.audit", "lane/a", [{"failed", "A"}, {"ok", "A"}])

    assert [%{step: "deps.audit", catches: 0, flakes: 1, proposal: "fix the flake"} = p] =
             Report.proposals(Report.rows([], events), %{}, @now)

    assert Report.render([p], facts()) =~ ~r/\| `deps.audit` \| prepush \| 0 \|.*fix the flake/
  end

  @tag subject: "verification/FR-1184/S3"
  test "failed rows with no lane and no tree count one catch each" do
    rows = Report.rows([ledger("precommit", "format", 2, "failed", 3)], [])

    assert [%{step: "format", catches: 2, flakes: 0}] = Report.proposals(rows, %{}, @now)
  end

  test "a ledger row with an event of its time is counted once, by the event" do
    [event] = steps("precommit", "format", "lane/a", [{"failed", "A"}])
    [row] = String.split(ledger("precommit", "format", 1, "failed", 1), "\n", trim: true)
    row = row |> String.split("\t") |> List.replace_at(0, event["at"]) |> Enum.join("\t")

    assert [%{catches: 0, open: 1}] = Report.proposals(Report.rows([row], [event]), %{}, @now)
  end

  # A prepush step with three catches and median `median` beside a precommit
  # whose slowest step's median is 20 seconds.
  defp promotion(median) do
    caught =
      ledger("prepush", "deps.audit", 3, "failed", 30) <>
        ledger("prepush", "deps.audit", 2, "ok", 20)

    caught = String.replace(caught, "\t1.5\t", "\t#{median}\t")

    precommit =
      ledger("precommit", "format", 5, "ok", 60) <>
        String.replace(ledger("precommit", "credo", 5, "ok", 60), "\t1.5\t", "\t20.0\t")

    proposals = Report.proposals(Report.rows([caught, precommit]), %{}, @now)
    Enum.find(proposals, &(&1.step == "deps.audit"))
  end

  @tag subject: "verification/FR-1185/S1"
  test "a cheap prepush step that catches is proposed for precommit" do
    assert %{catches: 3, proposal: "promote to precommit"} = p = promotion(2)
    assert Report.render([p], facts()) =~ "promote to precommit"
    assert Report.render([p], facts()) =~ "Promotion: 2 or more catches"
  end

  @tag subject: "verification/FR-1185/S2"
  test "a slow prepush step that catches stays, naming what promotion adds" do
    assert %{catches: 3, proposal: "stay", why: why} = promotion(60)
    assert why =~ "promotion would add 40 s to precommit", why
  end

  # `gate_step` events of one lane, an hour apart and ending a day before now.
  defp steps(gate, step, lane, results) do
    count = length(results)

    for {{status, tree}, i} <- Enum.with_index(results) do
      at = DateTime.add(@now, -86_400 - (count - i) * 3_600) |> DateTime.to_iso8601()

      %{
        "kind" => "gate_step",
        "at" => at,
        "lane" => lane,
        "data" => %{
          "gate" => gate,
          "step" => step,
          "status" => status,
          "seconds" => 1.5,
          "tree" => tree
        }
      }
    end
  end

  defp ledger(gate, step, count, status, days_back) do
    start = DateTime.add(@now, -days_back, :day)
    spacing = div(days_back * 86_400, count)

    for i <- 0..(count - 1), into: "" do
      time = start |> DateTime.add(i * spacing) |> DateTime.to_iso8601()
      Enum.join([time, gate, step, status, "1.5", "abc1234"], "\t") <> "\n"
    end
  end

  defp in_window?(row), do: DateTime.compare(row.time, DateTime.add(@now, -56, :day)) != :lt

  defp facts(overrides \\ []),
    do:
      Keyword.merge(
        [unenforced: "66 (ceiling 66)", shares: {0, 0, 0}, since: "2026-10-24"],
        overrides
      )

  defp git!(dir, args), do: {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)

  defp git!(dir, args, input) do
    {_, 0} =
      System.cmd("sh", ["-c", ~s(git "$@" < "$0"), input | args], cd: dir, stderr_to_stdout: true)
  end

  # Each `{path, body}` is one commit on `main` that writes `body` to `path`.
  defp fast_import(commits, at) do
    for {{path, body}, n} <- Enum.with_index(commits), into: "" do
      """
      commit refs/heads/main
      committer t <t@t> #{at - length(commits) + n} +0000
      data 1
      c
      M 100644 inline #{path}
      data #{byte_size(body)}
      #{body}
      """
    end
  end
end
