defmodule Gatehouse.DocsReadsTest do
  @moduledoc """
  `Gatehouse.DocsReads`: reads of the agent docs per file and per section,
  from the transcripts of every projects directory, and only of the
  repository's own sessions.
  """
  # protects: verification/FR-1076
  use ExUnit.Case, async: true

  alias Gatehouse.DocsReads

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @testing Enum.map_join(1..30, "\n", &"Line #{&1}.") |> then(&"# Testing\n\n## Tiers\n\n#{&1}\n")

  @tag scenario: "verification/FR-1076/S1"
  @tag subject: "verification/FR-1076/S1/reads-from-two-config-dirs"
  test "two Reads under one projects dir and a sed under another are three reads, two whole",
       %{tmp_dir: tmp} do
    repo = checkout(tmp)
    config = Path.join(tmp, "config")
    work = Path.join(tmp, "work/projects")

    transcript(Path.join([config, "projects", DocsReads.escape(repo)]), "a.jsonl", [
      entry("Read", %{"file_path" => repo <> "/docs/agents/testing.md"}),
      entry("Read", %{"file_path" => repo <> "/.claude/worktrees/w1/docs/agents/testing.md"})
    ])

    transcript(Path.join(work, DocsReads.escape(repo <> "/.claude/worktrees/w2")), "b.jsonl", [
      entry("Bash", %{"command" => "sed -n 1,20p docs/agents/testing.md; echo done"})
    ])

    report = DocsReads.report(repo, repo, DocsReads.projects(config, [work]))

    assert report =~ "docs/agents/testing.md  bytes #{byte_size(@testing)}  reads 3  whole 2"
    assert report =~ "2 transcripts read an agent doc"
  end

  @tag scenario: "verification/FR-1076/S2"
  @tag subject: "verification/FR-1076/S2/another-repository-s-sessions"
  test "a directory named after another repository's path is not counted", %{tmp_dir: tmp} do
    repo = checkout(tmp)
    projects = Path.join(tmp, "projects")

    # A repository whose path holds this one's, as `/elsewhere/<repo>` does.
    transcript(Path.join(projects, DocsReads.escape("/elsewhere" <> repo)), "c.jsonl", [
      entry("Read", %{"file_path" => repo <> "/docs/agents/testing.md"})
    ])

    assert DocsReads.transcript_dirs(repo, projects) == []
    assert DocsReads.report(repo, repo, [projects]) =~ "reads 0  whole 0"
  end

  @tag subject: "Gatehouse.DocsReads.tool_reads/4"
  test "Read offsets and limits, cat, head and sed -n become line spans" do
    repo = "/repo/shop"
    docs = ["CLAUDE.md", "docs/agents/a.md"]

    assert DocsReads.tool_reads(
             "Read",
             %{"file_path" => repo <> "/CLAUDE.md", "offset" => 10, "limit" => 5},
             repo,
             docs
           ) == [{"CLAUDE.md", [{10, 14}]}]

    assert DocsReads.tool_reads(
             "Bash",
             %{"command" => "cat docs/agents/a.md | head -3"},
             repo,
             docs
           ) ==
             [{"docs/agents/a.md", [{1, :eof}]}]

    assert DocsReads.tool_reads("Bash", %{"command" => "head -n 40 docs/agents/a.md"}, repo, docs) ==
             [{"docs/agents/a.md", [{1, 40}]}]

    assert DocsReads.tool_reads(
             "Bash",
             %{"command" => "sed -n '1,9p;20p' ./docs/agents/a.md"},
             repo,
             docs
           ) == [{"docs/agents/a.md", [{1, 9}, {20, 20}]}]

    assert DocsReads.tool_reads("Bash", %{"command" => "cat ~/.claude/CLAUDE.md"}, repo, docs) ==
             []

    assert DocsReads.tool_reads(
             "Read",
             %{"file_path" => "/repo/shop-old/CLAUDE.md"},
             repo,
             docs
           ) == []
  end

  @spec_text """
  # billing

  ## Requirements

  ### Requirement: `billing/FR-001` - one

  Body one.

  #### Scenario: first {#billing/FR-001/S1}
  - **WHEN** a
  - **THEN** b

  ### Requirement: `billing/FR-002` - two

  Body two.
  """

  @tag subject: "Gatehouse.DocsReads.tally/2"
  test "a read of one requirement's lines counts that requirement and not its neighbour" do
    path = "openspec/specs/billing/spec.md"
    reads = [%{transcript: "t", path: path, spans: [{5, 12}]}]
    %{files: %{^path => file}} = DocsReads.tally(reads, %{path => @spec_text})

    assert Map.new(file.sections) == %{"### Requirement: `billing/FR-001` - one" => 1}
  end

  # A checkout under `tmp` whose `.gatehouse.exs` names its agent docs.
  defp checkout(tmp) do
    repo = Path.join(tmp, "repo")
    File.mkdir_p!(Path.join(repo, "docs/agents"))
    File.write!(Path.join(repo, ".gatehouse.exs"), ~s([docs: [paths: ["docs/agents/*.md"]]]\n))
    File.write!(Path.join(repo, "docs/agents/testing.md"), @testing)
    repo
  end

  defp transcript(dir, name, entries) do
    File.mkdir_p!(dir)
    File.write!(Path.join(dir, name), entries)
  end

  defp entry(name, input) do
    JSON.encode!(%{
      "timestamp" => "2026-10-16T00:00:00Z",
      "message" => %{"content" => [%{"type" => "tool_use", "name" => name, "input" => input}]}
    }) <> "\n"
  end
end
