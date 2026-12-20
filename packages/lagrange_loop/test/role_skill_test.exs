defmodule Lagrange.Loop.RoleSkillTest do
  # protects: each role runs a named skill and the run says which: a
  # plugin's skill is invoked by its qualified name, the reviewer runs
  # `review:` (default `lagrange-reviewer`) with its tools unchanged, a
  # start without `lagrange-lane-protocol` refuses before a paid turn, and
  # a session's first event names each skill with its source and the hash
  # of its whole directory.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Config, Prompt, Skills}

  @pre [validate: &__MODULE__.valid/2, prepare: false]

  def valid(_root, _change), do: :ok

  # A directory marketplace holding the gatehouse-openspec plugin, enabled
  # by the worktree's project settings.
  defp plugin!(dir, worktree) do
    market = Path.join(dir, "market")
    plugin = Path.join(market, "plugin")

    write!(market, ".claude-plugin/marketplace.json", ~s({"name": "gatehouse",
      "plugins": [{"name": "gatehouse-openspec", "source": "./plugin"}]}))

    write!(plugin, ".claude-plugin/plugin.json", ~s({"name": "gatehouse-openspec",
      "version": "0.1.0", "skills": ["./priv/skills/"]}))

    for skill <- ~w(lagrange-reviewer lagrange-lane-protocol) do
      write!(plugin, "priv/skills/#{skill}/SKILL.md", "---\nname: #{skill}\n---\n#{skill}\n")
    end

    write!(worktree, ".claude/settings.json", ~s({
      "enabledPlugins": {"gatehouse-openspec@gatehouse": true},
      "extraKnownMarketplaces": {"gatehouse": {"source": {"source": "directory", "path": #{inspect(market)}}}}
    }))

    plugin
  end

  @tag scenario: "coding-loop/FR-144/S1"
  test "the reviewer runs the plugin's lagrange-reviewer by its qualified name, read-only", %{
    dir: dir
  } do
    worktree = Path.join(dir, "worktree")
    plugin = plugin!(dir, worktree)
    config = Config.validate([])
    assert config[:skills][:review] == "lagrange-reviewer"

    assert {:ok, skill} = Skills.resolve(worktree, config[:skills][:review], config_dir: dir)
    assert skill.invoked == "gatehouse-openspec:lagrange-reviewer"

    prompt = Prompt.reviewer(config, skill.invoked, "c", ["1.1"], "the inputs")
    assert hd(String.split(prompt, "\n")) == "/gatehouse-openspec:lagrange-reviewer c"
    assert prompt =~ "\nTools: Read, Grep, Glob\n"

    [event] = Skills.records(worktree, [config[:skills][:review]], config_dir: dir)
    assert event["name"] == "lagrange-reviewer"
    assert event["invoked"] == "gatehouse-openspec:lagrange-reviewer"
    assert event["source"] == "gatehouse-openspec@0.1.0"
    assert event["hash"] == Skills.hash(Path.join(plugin, "priv/skills/lagrange-reviewer"))
    assert event["hash"] =~ ~r/^[0-9a-f]{64}$/
  end

  @tag scenario: "coding-loop/FR-144/S2"
  test "a start without lagrange-lane-protocol refuses before any paid turn", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, protocol: false)

    {{:refused, reasons}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], preflight: @pre, env: %{})

    assert [reason] = reasons
    assert reason =~ "`lagrange-lane-protocol`"
    assert ScriptedAgent.requests(script) == []
  end

  @tag scenario: "coding-loop/FR-144/S3"
  test "a line added under the skill's references between two sessions changes its hash", %{
    dir: dir
  } do
    skill = ".claude/skills/openspec-apply-change"

    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One", "1.2 Two"])}},
        config: "[batch_tasks: 1]",
        files: %{
          "#{skill}/SKILL.md" => "---\nname: openspec-apply-change\n---\nApply.\n",
          "#{skill}/references/steps.md" => "Step one.\n"
        }
      )

    add_line = fn request ->
      File.write!(
        Path.join([request.cwd, skill, "references", "steps.md"]),
        "Step one.\nStep two.\n"
      )
    end

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "a"}, run: add_line},
        %{write: %{"lib/b.ex" => "b"}}
      ])

    sessions = for e <- events(loop, "task_started"), e.data["skills"], do: e.data["skills"]
    assert length(sessions) == 2

    [first, second] =
      for skills <- sessions, do: Enum.find(skills, &(&1["name"] == "openspec-apply-change"))

    assert first["source"] == skill
    assert first["hash"] != second["hash"]

    assert Enum.find(hd(sessions), &(&1["name"] == "lagrange-lane-protocol"))
  end

  @pinned "deps/lagrange/packages/gatehouse_openspec/priv/claude_plugin/skills"

  @tag subject: "Lagrange.Loop.Skills.resolve/3"
  test "a platform skill the worktree neither tracks nor enables resolves to the pinned copy", %{
    dir: dir
  } do
    root = repo!(dir, %{})
    write!(root, @pinned <> "/lagrange-reviewer/SKILL.md", "---\nname: lagrange-reviewer\n---\n")

    assert {:ok, skill} = Skills.resolve(root, "lagrange-reviewer", config_dir: dir)
    assert skill.invoked == "lagrange-reviewer"
    assert skill.source == @pinned <> "/lagrange-reviewer"

    assert Lagrange.Loop.Finish.prompt(root, "c", "HEAD") =~
             "read `#{@pinned}/lagrange-reviewer/references/code-quality.md`"
  end

  @tag subject: "Lagrange.Loop.Preflight.machine/2"
  test "a tracked platform skill that differs from the pinned copy refuses the start, naming the skill and its fix",
       %{dir: dir} do
    root = repo!(dir, %{})
    write!(root, @pinned <> "/lagrange-lane-protocol/SKILL.md", "current\n")
    write!(root, @pinned <> "/lagrange-reviewer/SKILL.md", "current\n")
    write!(root, ".claude/skills/lagrange-reviewer/SKILL.md", "current\n")

    start = %{root: root, base: "main", config: Config.load(root), env: %{}}

    machine =
      &List.keyfind(Lagrange.Loop.Preflight.machine(start, database: fn -> :ok end), &1, 0)

    assert {"protocol", {:error, [reason]}} = machine.("protocol")
    assert reason =~ "`.claude/skills/lagrange-lane-protocol` differs from the pinned copy"
    assert reason =~ "mix gatehouse.openspec.skills"
    assert reason =~ "git rm -r .claude/skills/lagrange-lane-protocol"

    write!(root, ".claude/skills/lagrange-lane-protocol/SKILL.md", "current\n")
    assert {"protocol", :ok} = machine.("protocol")
  end

  @tag subject: "Lagrange.Loop.Finish.prompt/4"
  test "the review checks the diff against the product's coding rules and the economy checklist",
       %{dir: dir} do
    root = repo!(dir, %{})
    rules = [{"reuse", "read docs/agents/coding.md's reuse table first"}, {"x", "no doc"}]
    prompt = Lagrange.Loop.Finish.prompt(root, "c", "HEAD", rules)

    assert prompt =~ "the product's coding rules (CLAUDE.md, docs/agents/coding.md)"
    assert prompt =~ "no database call inside a loop or an Enum callback"
    assert prompt =~ "report each economy breach as a finding"
    assert Lagrange.Loop.Finish.prompt(root, "c", "HEAD") =~ "coding rules (CLAUDE.md)"
  end
end
