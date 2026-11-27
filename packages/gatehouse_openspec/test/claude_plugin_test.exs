defmodule Gatehouse.OpenSpec.ClaudePluginTest do
  use ExUnit.Case, async: true
  # guards: priv/claude_plugin

  @package Path.expand("..", __DIR__)
  @scripts Path.join(@package, "priv/claude_plugin/scripts")

  setup do
    dir =
      Path.join(
        System.tmp_dir!(),
        "claude-plugin-#{System.pid()}-#{System.unique_integer([:positive])}"
      )

    on_exit(fn -> File.rm_rf!(dir) end)
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    stub = Path.join(bin, "mix")

    File.write!(stub, """
    #!/usr/bin/env bash
    printf '%s\\n' "$*" >> "#{dir}/mix.log"
    printf '%s\\n' "${GATEHOUSE_ACTOR:-unset}" >> "#{dir}/actor.log"
    printf '%s\\n' "${MIX_DEPS_PATH:-unset}" >> "#{dir}/deps_path.log"
    if [ "${STUB_STATUS:-0}" = 75 ]; then
      printf 'environment: disk, 1.0 GB free, below the 8.0 GB floor\\n'
    else
      printf 'lib/broken.ex: fix: run mix format\\n'
    fi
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
    test "`#{command}` blocks on a failing guard with its report", ctx do
      assert {output, 2} = hook("precommit.sh", bash(unquote(command), ctx.project), ctx, "1")
      assert output =~ "lib/broken.ex: fix: run mix format"
      assert File.read!(ctx.log) == "gatehouse.step readonly\n"
    end
  end

  test "a guard that ends 75 blocks the commit and shows the environment line", ctx do
    assert {output, 2} = hook("precommit.sh", bash("git commit -m x", ctx.project), ctx, "75")
    assert output =~ "environment: disk"
    refute output =~ "lib/broken.ex"
  end

  test "a commit passes when the guards do, and the rest of the gate waits for the commit",
       ctx do
    assert {_, 0} = hook("precommit.sh", bash("git commit -m x", ctx.project), ctx)

    assert File.read!(ctx.log) ==
             "gatehouse.step readonly\ngatehouse.step test_integrity\n"
  end

  test "the guards an agent's commit runs name the agent as their actor", ctx do
    assert {_, 0} = hook("precommit.sh", bash("git commit -m x", ctx.project), ctx)
    assert File.read!(Path.join(ctx.dir, "actor.log")) == "agent\nagent\n"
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

  test "a subagent's start and stop are agent_run events", ctx do
    {_, 0} = System.cmd("git", ["init", "-q", ctx.project])
    input = %{session_id: "s1", agent_id: "a1", agent_type: "Explore", cwd: ctx.project}

    assert {_, 0} = hook("agent-run.sh", Map.put(input, :hook_event_name, "SubagentStart"), ctx)
    assert {_, 0} = hook("agent-run.sh", Map.put(input, :hook_event_name, "SubagentStop"), ctx)

    events = Gatehouse.Events.read(ctx.project, with_test: true)

    assert [
             %{"kind" => "agent_run", "data" => %{"phase" => "start"} = start} = first,
             %{"kind" => "agent_run", "data" => %{"phase" => "stop", "agent" => "a1"}}
           ] = events

    assert %{"agent" => "a1", "agent_type" => "Explore", "session" => "s1"} = start
    assert {:ok, _at, 0} = DateTime.from_iso8601(first["at"])
    assert first["actor"] == "person"
    assert is_binary(first["id"])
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
      manifest = JSON.decode!(File.read!(Path.join(@package, ".claude-plugin/plugin.json")))
      dirs = List.wrap(manifest["skills"])

      assert "./usage-rules/skills/" in dirs

      assert Enum.any?(
               dirs,
               &File.regular?(Path.join([@package, &1, "lagrange-orchestrator/SKILL.md"]))
             )
    end

    @tag scenario: "coding-loop/FR-120/S2"
    test "its frontmatter names it and the phrases that call it" do
      text = File.read!(Path.join(@orchestrator, "SKILL.md"))
      [_, frontmatter | _] = String.split(text, "---\n", parts: 3)

      assert frontmatter =~ ~r/^name: lagrange-orchestrator$/m
      [description] = Regex.run(~r/^description: (.+)$/m, frontmatter, capture: :all_but_first)
      assert description =~ "orchestrate the loop"
      assert description =~ "run the lagrange loop"
      assert description =~ "be the orchestrator"
      assert description =~ "drive the loop"
      assert length(String.split(text, "\n")) < 300
    end

    @lessons Path.expand("../../../openspec/lessons.tsv", __DIR__)

    @tag scenario: "coding-loop/FR-411/S1"
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "a practice without its evidence fails naming it", %{tmp_dir: dir} do
      text = File.read!(Path.join(@orchestrator, "references/practices.md"))
      copy = Path.join(dir, "practices.md")

      without = Regex.replace(~r/^Evidence: MEASURED 659 commits.*\n/m, text, "")
      refute without == text
      File.write!(copy, without)

      assert practice_failures(copy, @lessons) == [
               "8. Brief from an exact commit: no Evidence line"
             ]

      File.write!(
        copy,
        String.replace(text, "Evidence: MEASURED 659", "Evidence: lessons.tsv row 9999, 659")
      )

      assert practice_failures(copy, @lessons) == [
               "8. Brief from an exact commit: lessons.tsv row 9999 does not exist"
             ]
    end

    @tag scenario: "coding-loop/FR-411/S2"
    test "the shipped practices carry their evidence and SKILL.md points at them" do
      skill = File.read!(Path.join(@orchestrator, "SKILL.md"))
      practices = Path.join(@orchestrator, "references/practices.md")

      assert practice_failures(practices, @lessons) == []
      assert length(Regex.scan(~r/^### /m, File.read!(practices))) == 19
      assert skill =~ "references/practices.md"
      assert length(String.split(skill, "\n")) < 300
    end

    @tag scenario: "coding-loop/FR-696/S1"
    test "the operator card follows the tool list" do
      card = File.read!(Path.join(@orchestrator, "references/operator.md"))
      tools = File.read!(Path.join(@orchestrator, "references/tools.md"))

      [person, _] =
        String.split(tools, "## The person's", parts: 2)
        |> List.last()
        |> String.split("\n## ", parts: 2)

      more =
        String.replace(
          tools,
          person,
          String.replace(person, "`seen`,", "`seen`, `release --force`,")
        )

      assert card_failures(card, more) == ["release --force is missing from the card"]
      assert card_failures(card, tools) == []
      assert File.read!(Path.join(@orchestrator, "SKILL.md")) =~ "references/operator.md"
    end

    @tag scenario: "coding-loop/FR-120/S3"
    test "holds no Cyrillic" do
      for file <- Path.wildcard(Path.join(@orchestrator, "**/*.md")) do
        refute File.read!(file) =~ ~r/\p{Cyrillic}/u, Path.relative_to(file, @package)
      end
    end
  end

  describe "the reviewer skill" do
    @skills Path.join(@package, "priv/claude_plugin/skills")
    @reviewer [phrases: ["review a hand-back", "review this lane"]]

    @tag scenario: "coding-loop/FR-146/S1"
    test "ships named, short, in English, with every reference it names" do
      assert skill_failures(@skills, "lagrange-reviewer", @reviewer) == []
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "a reference it names that is missing fails naming the file", %{tmp_dir: dir} do
      File.cp_r!(@skills, dir)
      references = Path.join(dir, "lagrange-reviewer/references")
      File.rename!(Path.join(references, "landing.md"), Path.join(references, "land.md"))

      assert skill_failures(dir, "lagrange-reviewer", @reviewer) == [
               "lagrange-reviewer: names references/landing.md, which does not exist"
             ]
    end
  end

  describe "the lane protocol skill" do
    @skills Path.join(@package, "priv/claude_plugin/skills")
    @protocol [
      markers: [
        "-C",
        "--no-verify",
        "git stash",
        "task_commit",
        "English",
        "soft share",
        "## Hand-back"
      ]
    ]

    @tag scenario: "coding-loop/FR-147/S1"
    test "ships named, short, in English, with each rule's marker" do
      assert skill_failures(@skills, "lagrange-lane-protocol", @protocol) == []
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "a copy without the stash rule fails naming `git stash`", %{tmp_dir: dir} do
      File.cp_r!(@skills, dir)
      file = Path.join(dir, "lagrange-lane-protocol/SKILL.md")
      text = File.read!(file)
      without = Regex.replace(~r/^- \*\*Never a bare `git stash`\.\*\*.*?(?=^- )/ms, text, "")
      refute without == text
      File.write!(file, without)

      assert skill_failures(dir, "lagrange-lane-protocol", @protocol) == [
               "lagrange-lane-protocol: no marker `git stash`"
             ]
    end
  end

  describe "graded prompts" do
    @skills Path.join(@package, "priv/claude_plugin/skills")

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag scenario: "verification/FR-1061/S1"
    test "a lagrange skill without evals fails naming it", %{tmp_dir: dir} do
      File.cp_r!(@skills, dir)
      File.rm_rf!(Path.join(dir, "lagrange-reviewer/evals"))

      assert eval_failures(dir) == ["lagrange-reviewer: no evals/evals.json"]
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag scenario: "verification/FR-1061/S2"
    test "a prompt without expectations fails naming the skill and the prompt", %{tmp_dir: dir} do
      File.cp_r!(@skills, dir)
      file = Path.join(dir, "lagrange-reviewer/evals/evals.json")
      doc = JSON.decode!(File.read!(file))
      evals = List.update_at(doc["evals"], 1, &Map.put(&1, "expectations", []))
      File.write!(file, JSON.encode!(Map.put(doc, "evals", evals)))

      assert eval_failures(dir) == [
               "lagrange-reviewer: prompt 2 needs a prompt, an expected_output and expectations"
             ]
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "a skill with two prompts fails even when another has many", %{tmp_dir: dir} do
      File.cp_r!(@skills, dir)
      file = Path.join(dir, "lagrange-orchestrator/evals/evals.json")
      doc = JSON.decode!(File.read!(file))
      File.write!(file, JSON.encode!(Map.update!(doc, "evals", &Enum.take(&1, 2))))

      assert eval_failures(dir) == ["lagrange-orchestrator: 2 prompts, fewer than three"]
    end

    test "the shipped lagrange skills pass" do
      skills = for s <- File.ls!(@skills), String.starts_with?(s, "lagrange-"), do: s

      assert Enum.sort(skills) == [
               "lagrange-lane-protocol",
               "lagrange-orchestrator",
               "lagrange-reviewer"
             ]

      assert eval_failures(@skills) == []
    end
  end

  # `coding-loop/FR-146` and `FR-147`: a shipped skill's `name` is its
  # directory, its description holds each of `phrases`, its SKILL.md runs
  # under 200 lines and holds each of `markers`, none of its files holds
  # Cyrillic, and each `references/` file it names exists.
  defp skill_failures(skills, skill, opts) do
    dir = Path.join(skills, skill)
    text = File.read!(Path.join(dir, "SKILL.md"))
    [_, frontmatter | _] = String.split(text, "---\n", parts: 3)
    description = Regex.run(~r/^description: (.+)$/m, frontmatter, capture: :all_but_first)
    lines = length(String.split(text, "\n"))

    name =
      if frontmatter =~ ~r/^name: #{Regex.escape(skill)}$/m,
        do: [],
        else: ["#{skill}: name is not #{skill}"]

    phrases =
      for phrase <- Keyword.get(opts, :phrases, []),
          not (List.wrap(description) |> Enum.join() |> String.contains?(phrase)),
          do: "#{skill}: description lacks \"#{phrase}\""

    size = if lines < 200, do: [], else: ["#{skill}: #{lines} lines, not under 200"]

    cyrillic =
      for file <- Path.wildcard(Path.join(dir, "**/*.md")),
          File.read!(file) =~ ~r/\p{Cyrillic}/u,
          do: "#{skill}: Cyrillic in #{Path.relative_to(file, dir)}"

    markers =
      for marker <- Keyword.get(opts, :markers, []),
          not String.contains?(text, marker),
          do: "#{skill}: no marker `#{marker}`"

    references =
      for [ref] <- Regex.scan(~r{references/[\w.-]+\.md}, text, capture: :first) |> Enum.uniq(),
          not File.regular?(Path.join(dir, ref)),
          do: "#{skill}: names #{ref}, which does not exist"

    name ++ phrases ++ size ++ cyrillic ++ markers ++ references
  end

  defp card_failures(card, tools) do
    [_, person] = String.split(tools, "## The person's", parts: 2)
    [person | _] = String.split(person, ".", parts: 2)
    commands = &(Regex.scan(~r/`([a-z][^`]*)`/, &1, capture: :all_but_first) |> List.flatten())
    known = MapSet.new(commands.(tools), &hd(String.split(&1)))
    [_, named] = String.split(card, "## Commands only you run", parts: 2)

    missing =
      for command <- commands.(person),
          not String.contains?(card, "`#{command}`"),
          do: "#{command} is missing from the card"

    unknown =
      for command <- commands.(named),
          word = hd(String.split(command)),
          not MapSet.member?(known, word),
          do: "#{word} is not a loop command"

    missing ++ unknown
  end

  defp practice_failures(file, lessons) do
    rows =
      lessons |> File.read!() |> String.split("\n", trim: true) |> Enum.reject(&(&1 =~ ~r/^#/))

    for "### " <> section <- String.split(File.read!(file), ~r/^(?=### )/m),
        [name | body] = String.split(section, "\n"),
        failure <- evidence_failures(Enum.find(body, &String.starts_with?(&1, "Evidence:")), rows),
        do: "#{name}: #{failure}"
  end

  defp evidence_failures(nil, _rows), do: ["no Evidence line"]

  defp evidence_failures(line, rows) do
    for [n] <- Regex.scan(~r/lessons\.tsv row (\d+)/, line, capture: :all_but_first),
        String.to_integer(n) > length(rows),
        do: "lessons.tsv row #{n} does not exist"
  end

  # `verification/FR-1061`: each `lagrange-*` skill holds at least three
  # graded prompts, each with a prompt, an expected output and expectations.
  defp eval_failures(skills) do
    for skill <- Enum.sort(File.ls!(skills)),
        String.starts_with?(skill, "lagrange-"),
        failure <- skill_eval_failures(skills, skill),
        do: failure
  end

  defp skill_eval_failures(skills, skill) do
    case File.read(Path.join([skills, skill, "evals/evals.json"])) do
      {:error, _} ->
        ["#{skill}: no evals/evals.json"]

      {:ok, text} ->
        evals = JSON.decode!(text)["evals"] || []

        few =
          if length(evals) < 3,
            do: ["#{skill}: #{length(evals)} prompts, fewer than three"],
            else: []

        few ++
          for eval <- evals, not graded?(eval) do
            "#{skill}: prompt #{eval["id"]} needs a prompt, an expected_output and expectations"
          end
    end
  end

  defp graded?(eval) do
    is_binary(eval["prompt"]) and is_binary(eval["expected_output"]) and
      match?([_ | _], eval["expectations"])
  end
end
