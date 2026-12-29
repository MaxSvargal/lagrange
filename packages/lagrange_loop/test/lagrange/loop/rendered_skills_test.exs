defmodule Lagrange.Loop.RenderedSkillsTest do
  # protects: each kind loads the role's skill in its own format from the one
  # source, outside the change's tracked files, written again only when the
  # source's hash moves, and the first run event names the skill, the source
  # hash and the rendered hash (coding-loop/FR-189, design D8).
  use ExUnit.Case, async: true

  alias Lagrange.Loop.{RenderedSkill, Skills}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp source!(dir, text \\ "Code the task, then write the closing note.") do
    src = Path.join([dir, "source", "lagrange-coder"])
    File.mkdir_p!(src)
    File.write!(Path.join(src, "SKILL.md"), "---\nname: lagrange-coder\n---\n" <> text <> "\n")
    src
  end

  defp repo!(dir) do
    wt = Path.join(dir, "wt")
    File.mkdir_p!(wt)
    {_, 0} = System.cmd("git", ["-C", wt, "init", "-q"])
    File.write!(Path.join(wt, "a.txt"), "a")
    {_, 0} = System.cmd("git", ["-C", wt, "add", "a.txt"])

    {_, 0} =
      System.cmd("git", [
        "-C",
        wt,
        "-c",
        "user.name=t",
        "-c",
        "user.email=t@t",
        "commit",
        "-qm",
        "a"
      ])

    wt
  end

  defp status(wt), do: elem(System.cmd("git", ["-C", wt, "status", "--porcelain", "-uall"]), 0)

  @tag scenario: "coding-loop/FR-189/S1"
  test "a codex_cli coder reads the skill rendered into the provider's AGENTS.md", %{tmp_dir: dir} do
    src = source!(dir)
    home = Path.join(dir, "codex-a")

    assert {:ok, record} = RenderedSkill.render(:codex_cli, src, config_dir: home)
    agents = File.read!(Path.join(home, "AGENTS.md"))
    assert agents =~ "Code the task, then write the closing note."
    refute agents =~ "name: lagrange-coder"

    rendered = :crypto.hash(:sha256, agents) |> Base.encode16(case: :lower)

    assert RenderedSkill.event(record) == %{
             "skill" => "lagrange-coder",
             "source_sha256" => Skills.hash(src),
             "rendered_sha256" => rendered
           }
  end

  @tag scenario: "coding-loop/FR-189/S2"
  test "a skill rendered into the worktree leaves git status clean", %{tmp_dir: dir} do
    src = source!(dir)
    wt = repo!(dir)

    for kind <- [:cursor_cli, :claude_cli] do
      assert {:ok, %{"path" => path}} = RenderedSkill.render(kind, src, worktree: wt)
      assert File.exists?(path)
    end

    assert status(wt) == ""
  end

  @tag scenario: "coding-loop/FR-189/S3"
  test "a moved source renders again and names the new hash; an unchanged one is not rewritten",
       %{tmp_dir: dir} do
    src = source!(dir)
    home = Path.join(dir, "codex-a")

    {:ok, first} = RenderedSkill.render(:codex_cli, src, config_dir: home)
    assert first["written"]
    {:ok, same} = RenderedSkill.render(:codex_cli, src, config_dir: home)
    refute same["written"]
    assert same["rendered_sha256"] == first["rendered_sha256"]

    source!(dir, "Code the task; run the focused tests first.")
    {:ok, moved} = RenderedSkill.render(:codex_cli, src, config_dir: home)
    assert moved["written"]
    assert moved["source_sha256"] == Skills.hash(src)
    assert moved["source_sha256"] != first["source_sha256"]
    assert File.read!(Path.join(home, "AGENTS.md")) =~ "run the focused tests first"
  end

  @tag scenario: "coding-loop/FR-189/S4"
  test "an api reviewer's system prompt begins with the skill's text", %{tmp_dir: dir} do
    src = source!(dir, "Review the batch against its specs.")

    {:ok, record} = RenderedSkill.render(:api, src)
    system = RenderedSkill.system(record, "the turn's own system prompt")

    assert String.starts_with?(system, "Review the batch against its specs.")
    assert %{"source_sha256" => s, "rendered_sha256" => r} = RenderedSkill.event(record)
    assert s == Skills.hash(src)
    assert r == :crypto.hash(:sha256, record["system_head"]) |> Base.encode16(case: :lower)
  end
end
