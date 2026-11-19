defmodule Gatehouse.AppendOnly.AttributesTest do
  @moduledoc """
  `verification/FR-1292`: a tracked file declared under `append_only:` with
  no `merge=union` is a finding naming the `.gitattributes` line to add, and
  a log the check passes merges two appending branches with no conflict.
  """
  use ExUnit.Case, async: true

  # protects: verification/FR-1292, a declared append-only log that merges as text and stops a lane's merge on a conflict

  alias Gatehouse.AppendOnly.Attributes
  alias Gatehouse.GitFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @log "docs/agents/measurements.md"
  @config ~s([append_only: ["docs/agents/measurements.md", "openspec/*.tsv"]])

  defp repo!(dir, attributes) do
    GitFixture.repo!(dir, %{
      ".gatehouse.exs" => @config,
      ".gitattributes" => attributes,
      @log => "| date | what |\n"
    })
  end

  @tag scenario: "verification/FR-1292/S1"
  test "verification/FR-1292/S1 a declared log without the attribute names the line to add",
       %{tmp_dir: dir} do
    repo!(dir, "")

    assert [finding] = Attributes.findings(dir)
    assert finding.file == @log
    assert finding.message =~ "`docs/agents/measurements.md merge=union`"

    GitFixture.put!(dir, ".gitattributes", "docs/agents/measurements.md merge=bookkeeping\n")
    assert [%{file: @log}] = Attributes.findings(dir)

    GitFixture.put!(dir, ".gitattributes", "docs/agents/measurements.md merge=union\n")
    assert Attributes.findings(dir) == []
  end

  @tag scenario: "verification/FR-1292/S1"
  test "a glob names its own line, and an undeclared file or a non-git root gives no finding",
       %{tmp_dir: dir} do
    repo = Path.join(dir, "repo")
    File.mkdir_p!(repo)
    repo!(repo, "docs/agents/measurements.md merge=union\n")
    GitFixture.put!(repo, "openspec/lessons.tsv", "a\n")
    GitFixture.put!(repo, "notes.md", "a\n")
    GitFixture.commit!(repo, "more")

    assert [finding] = Attributes.findings(repo)
    assert finding.file == "openspec/lessons.tsv"
    assert finding.message =~ "`openspec/*.tsv merge=union`"

    plain = Path.join(dir, "plain")
    GitFixture.put!(plain, ".gatehouse.exs", @config)
    GitFixture.put!(plain, @log, "a\n")
    assert Attributes.findings(plain) == []

    undeclared = Path.join(dir, "undeclared")
    File.mkdir_p!(undeclared)
    GitFixture.repo!(undeclared, %{".gatehouse.exs" => "[]", @log => "a\n"})
    assert Attributes.findings(undeclared) == []
  end

  @tag scenario: "verification/FR-1292/S2"
  test "verification/FR-1292/S2 two branches that append to a log the check passes merge with both rows",
       %{tmp_dir: dir} do
    passed =
      for value <- ["text", "binary", "bookkeeping", "union"],
          repo = Path.join(dir, value),
          File.mkdir_p!(repo),
          repo!(repo, "#{@log} merge=#{value}\n"),
          Attributes.findings(repo) == [] do
        GitFixture.git!(repo, ["checkout", "-q", "-b", "lane"])
        append!(repo, "| 2026-11-15 | lane row |\n")
        GitFixture.git!(repo, ["checkout", "-q", "main"])
        append!(repo, "| 2026-11-15 | main row |\n")

        {out, status} =
          System.cmd(
            "git",
            ["-c", "user.name=t", "-c", "user.email=t@t", "merge", "-q", "--no-edit", "lane"],
            cd: repo,
            stderr_to_stdout: true
          )

        assert status == 0, "merge=#{value} passed the check but the merge stopped: #{out}"
        log = File.read!(Path.join(repo, @log))
        assert log =~ "lane row"
        assert log =~ "main row"
        value
      end

    assert passed == ["union"]
  end

  defp append!(repo, row) do
    File.write!(Path.join(repo, @log), row, [:append])
    GitFixture.commit!(repo, row)
  end
end
