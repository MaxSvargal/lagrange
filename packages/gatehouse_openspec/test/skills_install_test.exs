defmodule Gatehouse.OpenSpec.SkillsInstallTest do
  @moduledoc "`coding-loop/FR-128` to `FR-131`, `FR-380` and `FR-383`: the skills install for agent harnesses."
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
    # Its own repository, so the operator role never reaches the checkout around tmp/.
    git(project, ["init", "-b", "main", "-q"])
    {:ok, source: source, project: project}
  end

  defp git(root, args) do
    {out, 0} =
      System.cmd(
        "git",
        ~w(-c user.name=t -c user.email=t@t -c core.hooksPath=/dev/null -c commit.gpgsign=false) ++
          args,
        cd: root,
        stderr_to_stdout: true
      )

    out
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
  defp record(ctx), do: record(ctx, ".gatehouse/skills.json")
  defp record(ctx, rel), do: JSON.decode!(File.read!(path(ctx, rel)))["files"]
  defp sha(text), do: :crypto.hash(:sha256, text) |> Base.encode16(case: :lower)

  defp declare(ctx, names) do
    File.write!(path(ctx, ".gatehouse.exs"), inspect(skills: [only: names]))
    SkillsInstall.declared(ctx.project)
  end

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

      result = run(ctx, :install, [:claude, :cursor], role: :operator, loop?: true)

      assert result.reports == []
      claude = JSON.decode!(File.read!(path(ctx, ".mcp.json")))["mcpServers"]
      assert claude == %{"other" => other, "lagrange-loop" => @entry}
      cursor = JSON.decode!(File.read!(path(ctx, ".cursor/mcp.json")))["mcpServers"]
      assert cursor == %{"lagrange-loop" => @entry}

      assert %{reports: []} =
               run(ctx, :check, [:claude, :cursor], role: :operator, loop?: true)

      run(ctx, :uninstall, [:claude, :cursor], role: :operator)
      assert JSON.decode!(File.read!(path(ctx, ".mcp.json")))["mcpServers"] == %{"other" => other}
    end

    @tag scenario: "coding-loop/FR-131/S2"
    test "no loop, no entry", ctx do
      result = run(ctx, :install, [:claude, :cursor], role: :operator)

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

      result = run(ctx, :install, [:cursor], role: :operator, loop?: true)

      assert result.reports == [{:foreign, ".cursor/mcp.json#lagrange-loop"}]

      assert JSON.decode!(File.read!(path(ctx, ".cursor/mcp.json")))["mcpServers"][
               "lagrange-loop"
             ] == mine
    end

    @tag scenario: "coding-loop/FR-131/S4"
    test "the loop role removes the entry it recorded", ctx do
      File.write!(
        path(ctx, ".mcp.json"),
        JSON.encode!(%{"mcpServers" => %{"lagrange-loop" => @entry}})
      )

      File.mkdir_p!(path(ctx, ".gatehouse"))

      File.write!(
        path(ctx, ".gatehouse/skills.json"),
        JSON.encode!(%{"files" => %{".mcp.json#lagrange-loop" => sha(JSON.encode!(@entry))}})
      )

      result = run(ctx, :install, [:claude], loop?: true)

      assert result.reports == []
      assert {:removed, ".mcp.json#lagrange-loop"} in result.changed
      refute File.exists?(path(ctx, ".mcp.json"))
      refute Map.has_key?(record(ctx), ".mcp.json#lagrange-loop")
    end

    @tag scenario: "coding-loop/FR-131/S5"
    test "Codex gets its own config file", ctx do
      result = run(ctx, :install, [:codex], role: :operator, loop?: true)

      assert result.reports == []
      toml = File.read!(path(ctx, ".codex/config.toml"))
      assert toml =~ "[mcp_servers.lagrange-loop]\n"
      assert toml =~ ~s(command = "mix"\n)
      assert toml =~ ~s(args = ["lagrange.loop", "mcp"]\n)

      assert %{changed: [], reports: []} =
               run(ctx, :install, [:codex], role: :operator, loop?: true)
    end

    test "user scope writes no entry and says how to add one", ctx do
      result = run(ctx, :install, [:claude], role: :operator, scope: :user, loop?: true)
      refute File.exists?(path(ctx, ".mcp.json"))
      assert Enum.any?(result.notes, &(&1 =~ "claude mcp add lagrange-loop"))
    end
  end

  describe "a consumer product's operator" do
    @settings ".claude/settings.local.json"

    @tag scenario: "coding-loop/FR-10307/S1"
    test "Claude Code gets the plugin enabled at local scope", ctx do
      File.mkdir_p!(path(ctx, ".claude"))
      File.write!(path(ctx, @settings), JSON.encode!(%{"permissions" => %{"allow" => ["Bash"]}}))

      assert %{reports: []} = run(ctx, :install, [:claude], role: :operator)
      settings = JSON.decode!(File.read!(path(ctx, @settings)))
      assert settings["enabledPlugins"] == %{"gatehouse-openspec@gatehouse" => true}
      assert settings["permissions"] == %{"allow" => ["Bash"]}
      assert %{reports: []} = run(ctx, :check, [:claude], role: :operator)

      run(ctx, :uninstall, [:claude], role: :operator)

      assert JSON.decode!(File.read!(path(ctx, @settings))) == %{
               "permissions" => %{"allow" => ["Bash"]}
             }

      File.rm!(path(ctx, @settings))
      run(ctx, :install, [:claude, :codex])
      run(ctx, :install, [:codex], role: :operator)
      refute File.exists?(path(ctx, @settings))
    end

    @tag scenario: "coding-loop/FR-10307/S2"
    test "a loop host's MCP entry runs the server there over ssh", ctx do
      host = {"gate@10.0.0.7", "~/loops/shop"}
      remote = "cd ~/loops/shop && mix lagrange.loop mcp"

      assert %{reports: []} = run(ctx, :install, [:claude, :codex], role: :operator, host: host)

      assert JSON.decode!(File.read!(path(ctx, ".mcp.json")))["mcpServers"]["lagrange-loop"] ==
               %{"command" => "ssh", "args" => ["gate@10.0.0.7", remote]}

      toml = File.read!(path(ctx, ".codex/config.toml"))
      assert toml =~ ~s(command = "ssh"\n)
      assert toml =~ ~s(args = ["gate@10.0.0.7", "#{remote}"]\n)
    end

    @tag scenario: "coding-loop/FR-10307/S3"
    test "the estate names the loop host of this checkout's repository" do
      estate = %{
        repos: %{"shop" => %{host: "loop"}, "lib" => %{host: nil}},
        hosts: %{"loop" => %{loop_owner: "gate", address: "10.0.0.7"}}
      }

      located = &{:ok, %{source: &1, repo: &2, estate: estate}}

      assert SkillsInstall.loop_host(located.(:pointer, "shop")) ==
               {"gate@10.0.0.7", "~/loops/shop"}

      assert SkillsInstall.loop_host(located.(:env, "shop")) == {"gate@10.0.0.7", "~/loops/shop"}
      assert SkillsInstall.loop_host(located.(:host_copy, "shop")) == nil
      assert SkillsInstall.loop_host(located.(:pointer, "lib")) == nil
      assert SkillsInstall.loop_host(located.(:pointer, nil)) == nil
      assert SkillsInstall.loop_host(:none) == nil
      assert SkillsInstall.loop_host({:error, "bad"}) == nil
    end
  end

  describe "harnesses" do
    @tag scenario: "coding-loop/FR-128/S4"
    test "Codex and the shared folder get one copy", ctx do
      result = run(ctx, :install, [:claude, :codex, :agents, :cursor])

      assert result.reports == []

      for dir <- ~w(.claude/skills .agents/skills) do
        assert File.read!(path(ctx, "#{dir}/#{@skill}/SKILL.md")) ==
                 File.read!(Path.join(ctx.source, "#{@skill}/SKILL.md"))
      end

      refute File.exists?(path(ctx, ".cursor/skills"))

      shared =
        record(ctx) |> Map.keys() |> Enum.filter(&String.starts_with?(&1, ".agents/skills/"))

      assert Enum.sort(shared) == Enum.sort(Enum.map(shipped_files(ctx), &".agents/skills/#{&1}"))
    end
  end

  describe "the product's declaration" do
    @lane "lagrange-lane-protocol"
    @reviewer "lagrange-reviewer"

    @tag scenario: "coding-loop/FR-380/S1"
    test "only the declared skills are installed", ctx do
      declared = declare(ctx, [@lane])

      assert %{reports: []} = run(ctx, :install, [:claude], declared: declared)

      assert File.ls!(path(ctx, ".claude/skills")) == [@lane]

      assert Enum.all?(
               Map.keys(record(ctx)),
               &String.starts_with?(&1, ".claude/skills/#{@lane}/")
             )

      assert %{reports: [], changed: []} = run(ctx, :check, [:claude], declared: declared)
    end

    @tag scenario: "coding-loop/FR-380/S2"
    test "a skill no longer declared is removed", ctx do
      run(ctx, :install, [:claude])
      edited = ".claude/skills/#{@reviewer}/SKILL.md"
      File.write!(path(ctx, edited), "mine\n", [:append])
      File.rm_rf!(path(ctx, ".claude/skills/#{@skill}"))

      result = run(ctx, :install, [:claude], declared: declare(ctx, [@lane]))

      assert result.reports == [{:edited, edited}]
      assert File.read!(path(ctx, edited)) =~ "mine"

      assert Path.wildcard(path(ctx, ".claude/skills/#{@reviewer}/**/*"))
             |> Enum.filter(&File.regular?/1) == [path(ctx, edited)]

      refute Enum.any?(Map.keys(record(ctx)), &String.contains?(&1, @skill))
      assert Map.has_key?(record(ctx), ".claude/skills/#{@lane}/SKILL.md")
    end

    @tag scenario: "coding-loop/FR-380/S3"
    test "check tells a stale row from a missing file", ctx do
      declared = declare(ctx, [@lane])
      run(ctx, :install, [:claude], declared: declared)
      File.rm!(path(ctx, ".claude/skills/#{@lane}/SKILL.md"))
      row = ".claude/skills/#{@skill}/SKILL.md"

      File.write!(
        path(ctx, ".gatehouse/skills.json"),
        JSON.encode!(%{"files" => Map.put(record(ctx), row, sha("shipped"))})
      )

      result = run(ctx, :check, [:claude], declared: declared)

      assert Enum.sort(result.reports) == [
               {:missing, ".claude/skills/#{@lane}/SKILL.md"},
               {:stale, row}
             ]
    end

    @tag scenario: "coding-loop/FR-380/S4"
    test "an unknown name is refused", ctx do
      declared = declare(ctx, ["lagrange-lane-protocl"])

      assert_raise ArgumentError,
                   ~r/lagrange-lane-protocl, not shipped.*lagrange-lane-protocol/,
                   fn ->
                     run(ctx, :install, [:claude], declared: declared)
                   end

      refute File.exists?(path(ctx, ".claude"))
      refute File.exists?(path(ctx, ".gatehouse"))
    end

    test "no key declares every shipped skill", ctx do
      assert SkillsInstall.declared(ctx.project) == nil
      File.write!(path(ctx, ".gatehouse.exs"), "[skills: [only: :all]]")

      assert_raise ArgumentError, ~r/list of skill names/, fn ->
        SkillsInstall.declared(ctx.project)
      end
    end
  end

  describe "the operator role" do
    @local ".gatehouse/skills.local.json"

    defp operator_checkout(ctx) do
      declared = declare(ctx, ["lagrange-lane-protocol"])
      run(ctx, :install, [:claude, :codex], declared: declared, loop?: true)
      git(ctx.project, ["add", "-A"])
      git(ctx.project, ["commit", "-q", "-m", "loop skills"])
      declared
    end

    defp exclude(ctx), do: path(ctx, ".git/info/exclude")

    @tag scenario: "coding-loop/FR-383/S1"
    test "the operator's files stay out of git", ctx do
      declared = operator_checkout(ctx)
      before = File.read!(path(ctx, ".gatehouse/skills.json"))

      result =
        run(ctx, :install, [:claude, :codex], role: :operator, declared: declared, loop?: true)

      assert result.reports == []

      for rel <- ~w(.claude/skills/#{@skill}/SKILL.md .agents/skills/lagrange-reviewer/SKILL.md
                   .mcp.json .codex/config.toml) do
        assert File.regular?(path(ctx, rel)), rel
      end

      local = record(ctx, @local)
      assert Map.has_key?(local, ".claude/skills/#{@skill}/SKILL.md")
      assert Map.has_key?(local, ".mcp.json#lagrange-loop")
      assert Map.has_key?(local, ".codex/config.toml")
      assert File.read!(path(ctx, ".gatehouse/skills.json")) == before
      refute File.exists?(path(ctx, ".gitignore"))
      assert git(ctx.project, ["status", "--porcelain", "--untracked-files=all"]) == ""
    end

    @tag scenario: "coding-loop/FR-383/S2"
    test "check and uninstall work on the operator's files", ctx do
      declared = operator_checkout(ctx)
      opts = [role: :operator, declared: declared, loop?: true]
      run(ctx, :install, [:claude, :codex], opts)
      edited = ".claude/skills/#{@skill}/SKILL.md"
      File.write!(path(ctx, edited), "mine\n", [:append])
      File.write!(exclude(ctx), String.replace(File.read!(exclude(ctx)), "/.mcp.json\n", ""))
      loop_before = File.read!(path(ctx, ".gatehouse/skills.json"))

      check = run(ctx, :check, [:claude, :codex], opts)
      assert Enum.sort(check.reports) == [{:edited, edited}, {:unexcluded, "/.mcp.json"}]

      result = run(ctx, :uninstall, [:claude, :codex], opts)

      assert result.reports == [{:edited, edited}]
      assert File.exists?(path(ctx, edited))
      refute File.exists?(path(ctx, ".claude/skills/#{@skill}/references"))
      refute File.exists?(path(ctx, ".agents/skills/lagrange-reviewer"))
      refute File.exists?(path(ctx, ".mcp.json"))
      refute File.exists?(path(ctx, ".codex/config.toml"))
      assert File.regular?(path(ctx, ".claude/skills/lagrange-lane-protocol/SKILL.md"))
      assert File.read!(path(ctx, ".gatehouse/skills.json")) == loop_before
      assert Map.keys(record(ctx, @local)) == [edited]
    end

    @tag scenario: "coding-loop/FR-383/S3"
    test "a tracked target is left", ctx do
      declared = declare(ctx, ["lagrange-lane-protocol"])
      mine = JSON.encode!(%{"mcpServers" => %{"other" => %{"command" => "node"}}})
      File.write!(path(ctx, ".mcp.json"), mine)
      git(ctx.project, ["add", "-A"])
      git(ctx.project, ["commit", "-q", "-m", "tracked mcp"])

      result = run(ctx, :install, [:claude], role: :operator, declared: declared, loop?: true)

      assert result.reports == [{:tracked, ".mcp.json#lagrange-loop"}]
      assert File.read!(path(ctx, ".mcp.json")) == mine
      assert File.regular?(path(ctx, ".claude/skills/#{@skill}/SKILL.md"))
    end

    @tag scenario: "coding-loop/FR-383/S4"
    test "a skill moves between roles", ctx do
      run(ctx, :install, [:claude])
      declared = declare(ctx, ["lagrange-lane-protocol"])
      key = ".claude/skills/#{@skill}/SKILL.md"

      operator = run(ctx, :install, [:claude], role: :operator, declared: declared)

      assert operator.reports == []
      assert {:adopted, key} in operator.changed
      assert Map.has_key?(record(ctx, @local), key)

      loop = run(ctx, :install, [:claude], declared: declared)

      assert loop.reports == []
      assert File.regular?(path(ctx, key))
      refute Map.has_key?(record(ctx), key)
    end
  end
end
