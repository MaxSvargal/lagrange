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
