defmodule Ops.OrchestratorSkillNamesTest do
  @moduledoc """
  `coding-loop/FR-121` and `coding-loop/FR-124/S2`: every loop tool and mix
  task the orchestrator skill names exists, the tool reference carries every
  deciding command, and the escalation reference names every escalation
  entry and every refusal of `approve --by orchestrator`.
  """
  use ExUnit.Case, async: true
  # guards: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator

  @moduletag :tmp_dir

  @root Path.expand("../..", __DIR__)
  @skill Path.join(
           @root,
           "packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator"
         )
  @loop Mix.Tasks.Lagrange.Loop
  # A requirement number no spec holds, for a fixture spec only.
  @unheld_number 9999

  # Words that carry no meaning of their own when an escalation entry's
  # text is matched against a reference bullet.
  @glue ~w(a an the that its it or and as to of for on in by s is any whose)

  defmodule ServerWithoutSeen do
    @moduledoc false
    def tools,
      do: ~w(status inbox log results roadmap metrics report transcript limits rules scr tune
             answer approve priority pause resume deploy escalate comment plan gc stop run
             accept reject watch)
  end

  defmodule ServerWithoutList do
    @moduledoc false
  end

  test "the shipped skill passes" do
    assert check(@skill, @root, @loop) == []
  end

  @tag scenario: "coding-loop/FR-121/S1"
  test "a loop tool only another capability's spec names fails, naming the tool and the file",
       %{tmp_dir: dir} do
    skill = copy_skill(dir)
    append(skill, "references/tools.md", "\nBulk: `mcp__lagrange-loop__approve_all`.\n")
    specs = copy_specs(dir)

    put(specs, "openspec/changes/fixture/specs/testing/spec.md", """
    ### Requirement: `testing/FR-#{@unheld_number}` - the loop's MCP server approves in bulk

    The loop's MCP server SHALL offer `approve_all`.
    """)

    failures = check(skill, specs, Ops.NoLoopServerBuilt)

    assert [failure] = Enum.filter(failures, &(&1 =~ "approve_all"))
    assert failure =~ "references/tools.md"
    assert failures == [failure]
  end

  @tag scenario: "coding-loop/FR-121/S1"
  test "a misspelled loop tool in SKILL.md fails", %{tmp_dir: dir} do
    skill = copy_skill(dir)
    append(skill, "SKILL.md", "\nRead `mix lagrange.loop transcirpt RUN` first.\n")

    assert [failure] = check(skill, @root, Ops.NoLoopServerBuilt)
    assert failure =~ "`transcirpt`"
    assert failure =~ "SKILL.md"
  end

  @tag scenario: "coding-loop/FR-121/S2"
  test "a built server's tool list wins over the drafts", %{tmp_dir: dir} do
    skill = copy_skill(dir)
    assert "seen" in draft_loop_names(@root)

    failures = check(skill, @root, ServerWithoutSeen)

    assert [failure] = Enum.filter(failures, &(&1 =~ "`seen`"))
    assert failure =~ "server's tool list"
    refute Enum.any?(failures, &(&1 =~ "`status`"))
  end

  @tag scenario: "coding-loop/FR-121/S2"
  test "a server module that loads but lists no tools fails" do
    assert [failure] = check(@skill, @root, ServerWithoutList)
    assert failure =~ "tools/0"
  end

  @tag scenario: "coding-loop/FR-121/S3"
  test "a tool reference that omits a deciding command fails, naming it and FR-009",
       %{tmp_dir: dir} do
    skill = copy_skill(dir)
    tools = Path.join(skill, "references/tools.md")

    text =
      tools
      |> File.read!()
      |> String.replace(~r/`escalate`,\s*/, "")
      |> String.replace(~r/^\| `escalate ITEM.*\n/m, "")

    File.write!(tools, text)

    assert [failure] = check(skill, @root, Ops.NoLoopServerBuilt)
    assert failure =~ "`escalate`"
    assert failure =~ "coding-loop/FR-009"
  end

  @tag scenario: "coding-loop/FR-124/S2"
  test "an escalation reference missing an entry fails, naming the entry", %{tmp_dir: dir} do
    skill = copy_skill(dir)
    questions = Path.join(skill, "references/questions.md")
    text = File.read!(questions)
    File.write!(questions, String.replace(text, "- a `critical` change;\n", ""))

    assert [failure] = check(skill, @root, Ops.NoLoopServerBuilt)
    assert failure =~ "verification/FR-1008"
    assert failure =~ "a `critical` change"

    File.write!(
      questions,
      String.replace(text, "- a change request that belongs to a `critical` change;\n", "")
    )

    assert [failure] = check(skill, @root, Ops.NoLoopServerBuilt)
    assert failure =~ "coding-loop/FR-054"
    assert failure =~ "belongs to a `critical` change"
  end

  @tag scenario: "coding-loop/FR-124/S2"
  test "citing the requirements without listing their entries fails", %{tmp_dir: dir} do
    skill = copy_skill(dir)

    File.write!(Path.join(skill, "references/questions.md"), """
    ## Escalation: the person's, never yours

    Everything coding-loop FR-054 routes to the person, and every refusal of
    verification FR-1008.
    """)

    failures = check(skill, @root, Ops.NoLoopServerBuilt)

    assert Enum.count(failures, &(&1 =~ "coding-loop/FR-054")) >= 10
    refusals = Enum.filter(failures, &(&1 =~ "verification/FR-1008"))
    assert Enum.any?(refusals, &(&1 =~ "a `critical` change"))
    assert Enum.any?(refusals, &(&1 =~ "edits the principles"))
    assert Enum.any?(refusals, &(&1 =~ "proposed contract names a resource"))
  end

  # The check.

  defp check(skill, root, loop) do
    tools = tool_list(root, loop)

    loop_failures(skill, tools) ++
      mix_failures(skill, root) ++
      deciding_failures(skill, root) ++
      escalation_failures(skill, root)
  end

  defp tool_list(root, loop) do
    cond do
      not Code.ensure_loaded?(loop) ->
        {:drafts, draft_loop_names(root)}

      function_exported?(loop, :tools, 0) ->
        {:server, MapSet.new(loop.tools())}

      true ->
        {:error, "#{inspect(loop)} loads but exposes no tool list (tools/0)"}
    end
  end

  defp loop_failures(_skill, {:error, message}), do: [message]

  defp loop_failures(skill, {source, names}) do
    for {name, file} <- skill_loop_names(skill), name not in names do
      case source do
        :server ->
          "loop tool `#{name}` named in #{file} is not in the loop server's tool list"

        :drafts ->
          "loop tool `#{name}` named in #{file} is named by no coding-loop spec " <>
            "as `mix lagrange.loop #{name}` or by a requirement on the loop's MCP server"
      end
    end
  end

  defp skill_loop_names(skill) do
    named =
      for {file, text} <- skill_files(skill),
          re <- [~r/mix lagrange\.loop ([a-z][a-z_]*)/, ~r/mcp__lagrange-loop__([a-z][a-z_]*)/],
          [name] <- Regex.scan(re, text, capture: :all_but_first),
          do: {name, file}

    # references/tools.md writes each tool in command line form under its
    # `##` sections, apart from the mix commands section.
    reference =
      for section <- tools_sections(skill),
          not String.starts_with?(section, "## Mix"),
          [span] <- Regex.scan(~r/`([^`]+)`/, section, capture: :all_but_first),
          [word | _] = String.split(span),
          word =~ ~r/^[a-z][a-z_]*$/ and word != "mix",
          do: {word, "references/tools.md"}

    Enum.uniq(named ++ reference)
  end

  defp tools_sections(skill) do
    skill
    |> Path.join("references/tools.md")
    |> File.read!()
    |> String.split(~r/^(?=## )/m)
    |> Enum.filter(&String.starts_with?(&1, "## "))
  end

  defp draft_loop_names(root) do
    for {_id, text} <- requirements(root, "coding-loop"),
        name <- loop_names_in(text),
        into: MapSet.new(),
        do: name
  end

  defp loop_names_in(text) do
    named = Regex.scan(~r/mix lagrange\.loop ([a-z][a-z_]*)/, text, capture: :all_but_first)

    server =
      if text =~ ~r/MCP server|mix lagrange\.loop mcp|coding-loop\/FR-009\b/,
        do: Regex.scan(~r/`([a-z][a-z_]*)`/, text, capture: :all_but_first),
        else: []

    List.flatten(named ++ server)
  end

  defp mix_failures(skill, root) do
    aliases = root_aliases(root)
    open = open_change_text(root)

    for {task, file} <- skill_mix_tasks(skill),
        Mix.Task.get(task) == nil,
        task not in aliases,
        not String.contains?(open, "mix #{task}") do
      "mix task `#{task}` named in #{file} is neither loaded, a root alias, " <>
        "nor named by an open change"
    end
  end

  defp skill_mix_tasks(skill) do
    for {file, text} <- skill_files(skill),
        [code] <- Regex.scan(~r/```.*?```|`[^`\n]+`/s, text, capture: :all),
        [task] <- Regex.scan(~r/\bmix ([a-z][\w.]*\w)/, code, capture: :all_but_first),
        uniq: true,
        do: {task, file}
  end

  defp root_aliases(root) do
    text = File.read!(Path.join(root, "mix.exs"))
    [aliases] = Regex.run(~r/defp aliases do\n(.*?)\n  end/s, text, capture: :all_but_first)
    for [name] <- Regex.scan(~r/^\s+"?([\w.]+)"?: /m, aliases, capture: :all_but_first), do: name
  end

  defp open_change_text(root) do
    changes = Path.join(root, "openspec/changes")

    (Path.wildcard(Path.join(changes, "*/proposal.md")) ++
       Path.wildcard(Path.join(changes, "*/specs/**/*.md")))
    |> Enum.reject(&String.contains?(&1, "/archive/"))
    |> Enum.map_join("\n", &File.read!/1)
  end

  defp deciding_failures(skill, root) do
    commands =
      for {"coding-loop/FR-009", text} <- requirements(root, "coding-loop"),
          [list] <-
            Regex.scan(~r/A command that decides \(([^)]*)\)/, text, capture: :all_but_first),
          [name] <- Regex.scan(~r/`([a-z]+)`/, list, capture: :all_but_first),
          uniq: true,
          do: name

    tools = File.read!(Path.join(skill, "references/tools.md"))

    if commands == [] do
      ["coding-loop/FR-009 lists no deciding commands to check references/tools.md against"]
    else
      for name <- commands, not (tools =~ ~r/`#{name}[` ]/) do
        "deciding command `#{name}` of coding-loop/FR-009 is missing from references/tools.md"
      end
    end
  end

  defp escalation_failures(skill, root) do
    section =
      skill
      |> Path.join("references/questions.md")
      |> File.read!()
      |> String.split(~r/^## Escalation/m)
      |> Enum.at(1, "")

    bullets = bullets(section)

    refusal_bullets =
      section
      |> String.split(~r/\n\n+/)
      |> Enum.drop_while(&(not (&1 =~ "FR-1008")))
      |> Enum.drop(1)
      |> Enum.take(1)
      |> Enum.flat_map(&bullets/1)

    missing("coding-loop/FR-054", escalation_entries(root), bullets) ++
      missing("verification/FR-1008", refusals(root), refusal_bullets)
  end

  defp missing(id, [], _bullets),
    do: ["#{id}: found no entries to check references/questions.md against"]

  defp missing(id, entries, bullets) do
    for {text, words} <- entries,
        not Enum.any?(bullets, &MapSet.subset?(words, &1)),
        uniq: true do
      "#{id} entry missing from references/questions.md: #{text}"
    end
  end

  defp bullets(text) do
    for item <- String.split(text, ~r/^- /m) |> Enum.drop(1) do
      item |> String.split(~r/\n(?!  )/) |> hd() |> words()
    end
  end

  defp escalation_entries(root) do
    for {"coding-loop/FR-054", text} <- requirements(root, "coding-loop"),
        [list] <-
          Regex.scan(~r/The escalation items SHALL be: (.*?)\. A staging deploy/, text,
            capture: :all_but_first
          ),
        entry <- String.split(strip_ids(list), ";"),
        entry = trim_joint(entry),
        head =
          if(String.starts_with?(entry, "a change request"), do: ~w(change request), else: []),
        fragment <- fragments(entry),
        words = MapSet.union(words(fragment), MapSet.new(head)),
        MapSet.size(words) > length(head),
        do: {fragment, words}
  end

  defp refusals(root) do
    for {"verification/FR-1008", text} <- requirements(root, "verification"),
        [list] <-
          Regex.scan(~r/SHALL refuse, naming the reason, (.*?); those are the person's/, text,
            capture: :all_but_first
          ),
        entry <- String.split(strip_ids(list), ~r/, (?:and )?(?=a )/),
        fragment <- fragments(entry),
        words = words(fragment),
        MapSet.size(words) > 0,
        do: {fragment, words}
  end

  defp fragments(entry) do
    entry
    |> String.split(~r/,\s*|\s+or\s+|\s+and\s+/)
    |> Enum.map(&trim_joint/1)
    |> Enum.reject(&(&1 == ""))
  end

  defp trim_joint(text), do: text |> String.trim() |> String.replace(~r/^(and|or) /, "")

  defp strip_ids(text) do
    text
    |> String.replace(~r/\s*\(`[a-z-]+\/FR-\d+(\/S\d+)?`\)/, "")
    |> String.replace(~r/`[a-z-]+\/FR-\d+(\/S\d+)?`/, "")
  end

  defp words(text) do
    for [word] <- Regex.scan(~r/[a-z0-9_]+/, String.downcase(text)),
        word not in @glue,
        into: MapSet.new(),
        do: word
  end

  # Requirements of one capability, from the archive and from every change.
  defp requirements(root, capability) do
    files =
      Path.wildcard(Path.join(root, "openspec/specs/#{capability}/**/*.md")) ++
        Path.wildcard(Path.join(root, "openspec/changes/**/specs/#{capability}/**/*.md"))

    for file <- files,
        block <- file |> File.read!() |> String.split(~r/^### Requirement:/m) |> Enum.drop(1),
        [id] <- [Regex.run(~r/`([a-z-]+\/FR-\d+)`/, block, capture: :all_but_first) || []] do
      body = block |> String.split(~r/^#### Scenario/m) |> hd()
      {id, String.replace(body, ~r/\s+/, " ")}
    end
  end

  defp skill_files(skill) do
    for path <- Path.wildcard(Path.join(skill, "**/*.md")),
        do: {Path.relative_to(path, skill), File.read!(path)}
  end

  # Fixtures.

  defp copy_skill(dir) do
    target = Path.join(dir, "skill")
    File.cp_r!(@skill, target)
    target
  end

  defp copy_specs(dir) do
    target = Path.join(dir, "specs-root")
    File.mkdir_p!(target)
    File.cp_r!(Path.join(@root, "openspec"), Path.join(target, "openspec"))
    File.cp!(Path.join(@root, "mix.exs"), Path.join(target, "mix.exs"))
    target
  end

  defp append(skill, rel, text), do: File.write!(Path.join(skill, rel), text, [:append])

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end
end
