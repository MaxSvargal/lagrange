defmodule Gatehouse.OpenSpec.ClaudePluginTest do
  use ExUnit.Case, async: true
  # guards: priv/claude_plugin

  @package Path.expand("..", __DIR__)
  @scripts Path.join(@package, "priv/claude_plugin/scripts")

  setup do
    dir = Path.join(System.tmp_dir!(), "claude-plugin-#{System.unique_integer([:positive])}")
    on_exit(fn -> File.rm_rf!(dir) end)
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    stub = Path.join(bin, "mix")

    File.write!(stub, """
    #!/usr/bin/env bash
    printf '%s\\n' "$*" >> "#{dir}/mix.log"
    printf '%s\\n' "${GATEHOUSE_ACTOR:-unset}" >> "#{dir}/actor.log"
    printf '%s\\n' "${MIX_DEPS_PATH:-unset}" >> "#{dir}/deps_path.log"
    printf 'lib/broken.ex: fix: run mix format\\n'
    exit "${STUB_STATUS:-0}"
    """)

    File.chmod!(stub, 0o755)
    project = Path.join(dir, "project")
    File.mkdir_p!(Path.join(project, "lib"))
    File.write!(Path.join(project, ".gatehouse.exs"), "[]\n")
    File.write!(Path.join(project, "mix.exs"), "")
    {:ok, dir: dir, bin: bin, project: project, log: Path.join(dir, "mix.log")}
  end

  defp hook(script, input, ctx, status \\ "0") do
    input_file = Path.join(ctx.dir, "input.json")
    File.write!(input_file, JSON.encode!(input))

    System.shell("#{Path.join(@scripts, script)} < #{input_file} 2>&1",
      env: [
        {"PATH", ctx.bin <> ":" <> System.get_env("PATH")},
        {"STUB_STATUS", status},
        {"GATEHOUSE_ACTOR", "person"},
        {"MIX_DEPS_PATH", nil}
      ]
    )
  end

  defp bash(command, cwd), do: %{tool_input: %{command: command}, cwd: cwd}

  for command <- ["git commit -m x", "git add -A && git commit -qm x", "git -c a=b commit"] do
    test "`#{command}` blocks on a failing precommit with its report", ctx do
      assert {output, 2} = hook("precommit.sh", bash(unquote(command), ctx.project), ctx, "1")
      assert output =~ "lib/broken.ex: fix: run mix format"
      assert File.read!(ctx.log) == "precommit\n"
    end
  end

  test "a commit passes when precommit does", ctx do
    assert {_, 0} = hook("precommit.sh", bash("git commit -m x", ctx.project), ctx)
  end

  test "the gate an agent's commit runs names the agent as its actor", ctx do
    assert {_, 0} = hook("precommit.sh", bash("git commit -m x", ctx.project), ctx)
    assert File.read!(Path.join(ctx.dir, "actor.log")) == "agent\n"
  end

  for command <- ["git status", "git commit-tree abc", "ls commit", "git log --grep commit"] do
    test "`#{command}` runs no gate", ctx do
      assert {_, 0} = hook("precommit.sh", bash(unquote(command), ctx.project), ctx, "1")
      refute File.exists?(ctx.log)
    end
  end

  test "a project without .gatehouse.exs runs no gate", ctx do
    File.rm!(Path.join(ctx.project, ".gatehouse.exs"))
    assert {_, 0} = hook("precommit.sh", bash("git commit -m x", ctx.project), ctx, "1")
    refute File.exists?(ctx.log)
  end

  test "an edited test runs from its project and a failure goes back", ctx do
    file = Path.join(ctx.project, "test/a_test.exs")
    File.mkdir_p!(Path.dirname(file))

    assert {output, 2} = hook("scoped-tests.sh", %{tool_input: %{file_path: file}}, ctx, "1")
    assert output =~ "lib/broken.ex"
    assert File.read!(ctx.log) == "test #{file}\n"
  end

  test "an edited test in a package without deps runs on the gated root's deps", ctx do
    File.mkdir_p!(Path.join(ctx.project, "deps"))
    package = Path.join(ctx.project, "packages/p")
    File.mkdir_p!(Path.join(package, "test"))
    File.write!(Path.join(package, "mix.exs"), "")
    file = Path.join(package, "test/a_test.exs")

    assert {_, 0} = hook("scoped-tests.sh", %{tool_input: %{file_path: file}}, ctx)
    assert File.read!(ctx.log) == "test #{file}\n"

    assert File.read!(Path.join(ctx.dir, "deps_path.log")) ==
             Path.join(ctx.project, "deps") <> "\n"
  end

  test "an edited test in a project with its own deps keeps them", ctx do
    File.mkdir_p!(Path.join(ctx.project, "deps"))
    file = Path.join(ctx.project, "test/a_test.exs")

    assert {_, 0} = hook("scoped-tests.sh", %{tool_input: %{file_path: file}}, ctx)
    assert File.read!(Path.join(ctx.dir, "deps_path.log")) == "unset\n"
  end

  test "an edited source file runs no test", ctx do
    file = Path.join(ctx.project, "lib/a.ex")
    assert {_, 0} = hook("scoped-tests.sh", %{tool_input: %{file_path: file}}, ctx, "1")
    refute File.exists?(ctx.log)
  end

  test "the skills name no path of one repository" do
    files =
      Path.wildcard(Path.join(@package, "usage-rules/skills/*/SKILL.md")) ++
        Path.wildcard(Path.join(@package, "priv/claude_plugin/skills/**/*.md"))

    for file <- files,
        text = File.read!(file),
        path <- ["docs/agents/", "mix openspec.", "`openspec/promoted.tsv`", "obligations.lock"] do
      refute text =~ path, "#{Path.relative_to(file, @package)} names #{path}"
    end
  end

  test "the manifest's paths exist" do
    manifest = JSON.decode!(File.read!(Path.join(@package, ".claude-plugin/plugin.json")))

    assert manifest["skills"] == ["./usage-rules/skills/", "./priv/claude_plugin/skills/"]
    for dir <- manifest["skills"], do: assert(File.dir?(Path.join(@package, dir)))
    assert File.regular?(Path.join(@package, manifest["hooks"]))
  end

  describe "the orchestrator skill" do
    @orchestrator Path.join(@package, "priv/claude_plugin/skills/lagrange-orchestrator")

    @tag scenario: "coding-loop/FR-120/S1"
    test "ships in the manifest's second skills directory" do
      assert File.regular?(Path.join(@orchestrator, "SKILL.md"))
    end

    @tag scenario: "coding-loop/FR-120/S2"
    test "its frontmatter names it and the phrases that call it" do
      text = File.read!(Path.join(@orchestrator, "SKILL.md"))
      [_, frontmatter | _] = String.split(text, "---\n", parts: 3)

      assert frontmatter =~ ~r/^name: lagrange-orchestrator$/m
      [description] = Regex.run(~r/^description: (.+)$/m, frontmatter, capture: :all_but_first)
      assert description =~ "orchestrate the loop"
      assert description =~ "run the lagrange loop"
      assert length(String.split(text, "\n")) < 300
    end

    @tag scenario: "coding-loop/FR-120/S3"
    test "holds no Cyrillic" do
      for file <- Path.wildcard(Path.join(@orchestrator, "**/*.md")) do
        refute File.read!(file) =~ ~r/\p{Cyrillic}/u, Path.relative_to(file, @package)
      end
    end
  end
end
