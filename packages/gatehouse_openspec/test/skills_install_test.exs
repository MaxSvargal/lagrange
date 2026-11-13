defmodule Gatehouse.OpenSpec.SkillsInstallTest do
  @moduledoc "`coding-loop/FR-128` to `coding-loop/FR-131`: the skills install for Claude Code and Cursor."
  use ExUnit.Case, async: true
  # guards: lib/gatehouse/open_spec/skills_install.ex

  alias Gatehouse.OpenSpec.SkillsInstall

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @shipped Path.expand("../priv/claude_plugin/skills", __DIR__)
  @skill "lagrange-orchestrator"
  @entry %{"command" => "mix", "args" => ["lagrange.loop", "mcp"]}

  setup %{tmp_dir: dir} do
    source = Path.join(dir, "shipped")
    File.cp_r!(@shipped, source)
    project = Path.join(dir, "project")
    File.mkdir_p!(project)
    {:ok, source: source, project: project}
  end

  defp run(ctx, mode, agents, extra \\ []) do
    SkillsInstall.run(
      mode,
      Keyword.merge(
        [root: ctx.project, agents: agents, source: ctx.source, scope: :project, loop?: false],
        extra
      )
    )
  end

  defp path(ctx, rel), do: Path.join(ctx.project, rel)
  defp record(ctx), do: JSON.decode!(File.read!(path(ctx, ".gatehouse/skills.json")))["files"]

  defp shipped_files(ctx),
    do:
      for(
        f <- Path.wildcard(Path.join(ctx.source, "**/*")),
        File.regular?(f),
        do: Path.relative_to(f, ctx.source)
      )

  describe "installing" do
    @tag scenario: "coding-loop/FR-128/S1"
    test "both agents get one copy in .claude/skills, recorded by SHA-256", ctx do
      result = run(ctx, :install, [:claude, :cursor])

      assert result.reports == []

      for rel <- shipped_files(ctx) do
        installed = path(ctx, Path.join(".claude/skills", rel))
        assert File.read!(installed) == File.read!(Path.join(ctx.source, rel))
        sha = :crypto.hash(:sha256, File.read!(installed)) |> Base.encode16(case: :lower)
        assert record(ctx)[Path.join(".claude/skills", rel)] == sha
      end

      assert "#{@skill}/SKILL.md" in shipped_files(ctx)
      assert "#{@skill}/references/tools.md" in shipped_files(ctx)

      for skill <- ~w(lagrange-orchestrator lagrange-reviewer lagrange-lane-protocol),
          do: assert(File.regular?(path(ctx, ".claude/skills/#{skill}/SKILL.md")), skill)

      refute File.exists?(path(ctx, ".cursor/skills"))
    end

    @tag scenario: "coding-loop/FR-128/S2"
    test "Cursor alone gets .cursor/skills", ctx do
      run(ctx, :install, [:cursor])

      assert File.read!(path(ctx, ".cursor/skills/#{@skill}/SKILL.md")) ==
               File.read!(Path.join(ctx.source, "#{@skill}/SKILL.md"))

      refute File.exists?(path(ctx, ".claude/skills"))

      # Cursor requires the frontmatter name to match the skill's folder.
      for skill <- File.ls!(path(ctx, ".cursor/skills")) do
        text = File.read!(path(ctx, ".cursor/skills/#{skill}/SKILL.md"))
        assert text =~ ~r/\A---\n(?:.*\n)*?name: #{skill}\n/
        assert text =~ ~r/^description: \S/m
      end
    end

    @tag scenario: "coding-loop/FR-128/S3"
    test "a rerun writes nothing", ctx do
      run(ctx, :install, [:claude])
      installed = path(ctx, ".claude/skills/#{@skill}/SKILL.md")
      File.touch!(installed, {{2000, 1, 1}, {0, 0, 0}})
      before = File.stat!(installed).mtime

      assert %{changed: [], reports: []} = run(ctx, :install, [:claude])
      assert File.stat!(installed).mtime == before
    end

    test "an unknown agent is refused before anything is written", ctx do
      assert_raise ArgumentError, ~r/windsurf/, fn -> run(ctx, :install, [:claude, :windsurf]) end
      refute File.exists?(path(ctx, ".claude"))
    end
  end

  describe "never overwriting" do
    @tag scenario: "coding-loop/FR-129/S1"
    test "a hand-edited installed file is reported, not clobbered", ctx do
      run(ctx, :install, [:claude])
      installed = path(ctx, ".claude/skills/#{@skill}/SKILL.md")
      File.write!(installed, "my own notes\n", [:append])
      File.write!(Path.join(ctx.source, "#{@skill}/SKILL.md"), "shipped v2\n", [:append])

      result = run(ctx, :install, [:claude])

      assert result.reports == [{:edited, ".claude/skills/#{@skill}/SKILL.md"}]
      assert File.read!(installed) =~ "my own notes"
      refute File.read!(installed) =~ "shipped v2"
    end

    @tag scenario: "coding-loop/FR-129/S2"
    test "a file someone else put there is reported as foreign and left", ctx do
      foreign = path(ctx, ".claude/skills/#{@skill}/SKILL.md")
      File.mkdir_p!(Path.dirname(foreign))
      File.write!(foreign, "someone else's skill\n")

      result = run(ctx, :install, [:claude])

      assert {:foreign, ".claude/skills/#{@skill}/SKILL.md"} in result.reports
      assert File.read!(foreign) == "someone else's skill\n"
      refute Map.has_key?(record(ctx), ".claude/skills/#{@skill}/SKILL.md")
      assert File.exists?(path(ctx, ".claude/skills/#{@skill}/references/tools.md"))
    end

    @tag scenario: "coding-loop/FR-129/S3"
    test "a shipped update reaches an untouched copy", ctx do
      run(ctx, :install, [:claude])
      shipped = Path.join(ctx.source, "#{@skill}/references/tools.md")
      File.write!(shipped, "\nnew row\n", [:append])

      result = run(ctx, :install, [:claude])

      rel = ".claude/skills/#{@skill}/references/tools.md"
      assert result.changed == [{:updated, rel}]
      assert File.read!(path(ctx, rel)) == File.read!(shipped)

      assert record(ctx)[rel] ==
               :crypto.hash(:sha256, File.read!(shipped)) |> Base.encode16(case: :lower)
    end
  end

  describe "check and uninstall" do
    @tag scenario: "coding-loop/FR-130/S1"
    test "a fresh install checks clean", ctx do
      run(ctx, :install, [:claude, :cursor])
      assert %{reports: [], changed: []} = run(ctx, :check, [:claude, :cursor])
    end

    @tag scenario: "coding-loop/FR-130/S2"
    test "drift is named, not fixed", ctx do
      run(ctx, :install, [:claude])
      base = ".claude/skills/#{@skill}"
      File.rm!(path(ctx, "#{base}/references/lanes.md"))
      File.write!(path(ctx, "#{base}/references/tools.md"), "edited\n", [:append])
      File.write!(Path.join(ctx.source, "#{@skill}/references/questions.md"), "v2\n", [:append])

      before =
        for f <- Path.wildcard(path(ctx, "**/*"), match_dot: true),
            File.regular?(f),
            into: %{},
            do: {f, File.read!(f)}

      result = run(ctx, :check, [:claude])

      assert Enum.sort(result.reports) == [
               {:edited, "#{base}/references/tools.md"},
               {:missing, "#{base}/references/lanes.md"},
               {:outdated, "#{base}/references/questions.md"}
             ]

      after_check =
        for f <- Path.wildcard(path(ctx, "**/*"), match_dot: true),
            File.regular?(f),
            into: %{},
            do: {f, File.read!(f)}

      assert after_check == before
    end

    @tag scenario: "coding-loop/FR-130/S3"
    test "uninstall keeps an edited file", ctx do
      run(ctx, :install, [:claude])
      edited = ".claude/skills/#{@skill}/references/tools.md"
      File.write!(path(ctx, edited), "mine\n", [:append])

      result = run(ctx, :uninstall, [:claude])

      assert result.reports == [{:edited, edited}]
      assert Map.keys(record(ctx)) == [edited]
      assert File.exists?(path(ctx, edited))
      refute File.exists?(path(ctx, ".claude/skills/#{@skill}/SKILL.md"))

      assert Path.wildcard(path(ctx, ".claude/skills/**/*")) |> Enum.filter(&File.regular?/1) == [
               path(ctx, edited)
             ]

      File.rm!(path(ctx, edited))
      run(ctx, :uninstall, [:claude])
      refute File.exists?(path(ctx, ".gatehouse/skills.json"))
    end
  end

  describe "the loop's MCP entry" do
    @tag scenario: "coding-loop/FR-131/S1"
    test "both agents get the entry and other servers stay", ctx do
      other = %{"command" => "node", "args" => ["other.js"]}
      File.write!(path(ctx, ".mcp.json"), JSON.encode!(%{"mcpServers" => %{"other" => other}}))

      result = run(ctx, :install, [:claude, :cursor], loop?: true)

      assert result.reports == []
      claude = JSON.decode!(File.read!(path(ctx, ".mcp.json")))["mcpServers"]
      assert claude == %{"other" => other, "lagrange-loop" => @entry}
      cursor = JSON.decode!(File.read!(path(ctx, ".cursor/mcp.json")))["mcpServers"]
      assert cursor == %{"lagrange-loop" => @entry}
      assert %{reports: []} = run(ctx, :check, [:claude, :cursor], loop?: true)

      run(ctx, :uninstall, [:claude, :cursor])
      assert JSON.decode!(File.read!(path(ctx, ".mcp.json")))["mcpServers"] == %{"other" => other}
    end

    @tag scenario: "coding-loop/FR-131/S2"
    test "no loop, no entry", ctx do
      result = run(ctx, :install, [:claude, :cursor])

      refute File.exists?(path(ctx, ".mcp.json"))
      refute File.exists?(path(ctx, ".cursor/mcp.json"))
      assert Enum.any?(result.notes, &(&1 =~ "the loop is not installed"))
    end

    @tag scenario: "coding-loop/FR-131/S3"
    test "a person's own entry is reported as foreign and left", ctx do
      mine = %{"command" => "ssh", "args" => ["host", "cd /srv/app && mix lagrange.loop mcp"]}
      File.mkdir_p!(path(ctx, ".cursor"))

      File.write!(
        path(ctx, ".cursor/mcp.json"),
        JSON.encode!(%{"mcpServers" => %{"lagrange-loop" => mine}})
      )

      result = run(ctx, :install, [:cursor], loop?: true)

      assert result.reports == [{:foreign, ".cursor/mcp.json#lagrange-loop"}]

      assert JSON.decode!(File.read!(path(ctx, ".cursor/mcp.json")))["mcpServers"][
               "lagrange-loop"
             ] == mine
    end

    test "user scope writes no entry and says how to add one", ctx do
      result = run(ctx, :install, [:claude], scope: :user, loop?: true)
      refute File.exists?(path(ctx, ".mcp.json"))
      assert Enum.any?(result.notes, &(&1 =~ "claude mcp add lagrange-loop"))
    end
  end
end
