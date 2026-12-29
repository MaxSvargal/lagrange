defmodule Ops.OrchestratorSkillNamesTest do
  @moduledoc """
  `coding-loop/FR-121` and `coding-loop/FR-124/S2`: every loop tool and mix
  task the orchestrator skill names exists, the tool reference carries every
  deciding command, and the escalation reference names every escalation
  entry and every refusal of `approve --by orchestrator`.
  """
  use ExUnit.Case, async: true
  # guards: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @root Path.expand("../..", __DIR__)
  @skill Path.join(
           @root,
           "packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator"
         )
  # `coding-loop/FR-121`: a loop tool exists when the loop's MCP server lists
  # it, and until that server is built when a coding-loop spec names it.
  # `Mix.Tasks.Lagrange.Loop` is the CLI, not the MCP server (it has no `mcp`
  # command and lists no tools), so it is not the module that owns the tool
  # list; the shipped skill is checked against the drafts until the server lands.
  @loop Ops.NoLoopServerBuilt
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
    assert "seen" in Ops.SkillNames.draft_loop_names(@root)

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

  @tag scenario: "coding-loop/FR-199/S4"
  test "the tool reference names the ledger, the brief and the hand-off, and no lease" do
    tools = File.read!(Path.join(@skill, "references/tools.md"))
    loop = Ops.SkillNames.draft_loop_names(@root)

    for name <- ~w(ledger brief handoff window) do
      assert tools =~ ~r/`#{name}[` ]/, name
      assert name in loop, name
    end

    refute tools =~ ~r/\blease\b/

    lease_owners =
      for {id, text} <- Ops.SkillNames.requirements(@root, "coding-loop"),
          text =~ "mix lagrange.loop lease",
          uniq: true,
          do: id

    assert lease_owners in [[], ["coding-loop/FR-2138"]]
  end

  @tag scenario: "coding-loop/FR-756/S1"
  test "the skill states the window cycle" do
    skill = File.read!(Path.join(@skill, "SKILL.md"))

    for phrase <- [
          "`window open`",
          "`window --check`",
          "`window close",
          "`runway` item",
          "last act of every turn starts the background inbox wait",
          "`inbox\n--for orchestrator --wait 600`",
          "naming an outcome",
          "why it matters",
          "the queue limit",
          "`reliability`",
          "most likely to stop it",
          "only priority 1 and 2 work"
        ] do
      assert skill =~ phrase, phrase
    end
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
    Ops.SkillNames.name_failures(skill, root, loop) ++
      deciding_failures(skill, root) ++
      escalation_failures(skill, root)
  end

  defp deciding_failures(skill, root) do
    commands =
      for {"coding-loop/FR-009", text} <- Ops.SkillNames.requirements(root, "coding-loop"),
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
    for {"coding-loop/FR-054", text} <- Ops.SkillNames.requirements(root, "coding-loop"),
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
    for {"verification/FR-1008", text} <- Ops.SkillNames.requirements(root, "verification"),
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
    File.ln_s!(Path.join(@root, "packages"), Path.join(target, "packages"))
    target
  end

  defp append(skill, rel, text), do: File.write!(Path.join(skill, rel), text, [:append])

  defp put(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end
end
