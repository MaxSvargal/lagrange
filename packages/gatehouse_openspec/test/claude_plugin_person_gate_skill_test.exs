defmodule Gatehouse.OpenSpec.ClaudePluginPersonGateSkillTest do
  @moduledoc """
  The orchestrator skill says how a person-gated command is run and by whom
  (`coding-loop/FR-195`).
  """
  use ExUnit.Case, async: true

  # protects: coding-loop/FR-195

  @plugin Path.expand("../priv/claude_plugin", __DIR__)
  @skill Path.join(@plugin, "skills/lagrange-orchestrator/SKILL.md")
  @reference Path.join(@plugin, "skills/lagrange-orchestrator/references/person-gated.md")

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # The text with its line breaks as spaces, so a phrase may wrap.
  defp flat(path), do: path |> File.read!() |> String.replace(~r/\s+/, " ")

  @tag scenario: "coding-loop/FR-195/S1"
  test "the skill states both ways and the ban" do
    both = flat(@skill) <> flat(@reference)

    for words <- [
          "standing permission",
          "Yes, run it",
          "never ends a turn",
          "terminal tab",
          "Approved-By: orchestrator"
        ],
        do: assert(both =~ words, words)

    assert flat(@skill) =~ "references/person-gated.md"
    assert length(String.split(File.read!(@skill), "\n")) < 300
    refute both =~ ~r/\p{Cyrillic}/u
  end

  @tag scenario: "coding-loop/FR-195/S2"
  test "the printed recipe is the hook's digest", %{tmp_dir: dir} do
    command = "mix lagrange.loop accept 'add-x'  # $HOME"
    [recipe] = Regex.run(~r/```bash\n(.+?)```/s, File.read!(@reference), capture: :all_but_first)
    {digest, 0} = System.cmd("bash", ["-c", recipe], env: [{"COMMAND", command}])

    source = "[]\n"
    File.mkdir_p!(Path.join(dir, "_build"))
    File.write!(Path.join(dir, ".gatehouse.exs"), source)

    File.write!(
      Path.join(dir, "_build/gatehouse_person_gate.json"),
      JSON.encode!(%{
        hash: Base.encode16(:crypto.hash(:sha256, source), case: :lower),
        person_gated: [~w(mix lagrange.loop accept)],
        standing_permissions: []
      })
    )

    {_, 0} = System.cmd("git", ["init", "-q", dir])
    input = Path.join(dir, "input.json")
    File.write!(input, JSON.encode!(%{tool_input: %{command: command}, cwd: dir}))

    {out, 0} =
      System.shell(~s("#{@plugin}/scripts/person-gate.sh" < "#{input}"),
        env: [{"GATEHOUSE_ACTOR", "person"}]
      )

    reason = JSON.decode!(out)["hookSpecificOutput"]["permissionDecisionReason"]
    assert [[_, printed]] = Regex.scan(~r/cmd:(\w+)/, reason)
    assert String.trim(digest) == printed
  end

  @tag scenario: "coding-loop/FR-195/S3"
  test "the fallback needs the per-command answer" do
    assert [sentence] =
             Regex.run(~r/[^.]*run it in the person's terminal tab[^.]*\./, flat(@reference))

    assert sentence =~ "Only after the person answered `Yes, run it` to that exact command"
    assert sentence =~ "a subagent and a loop session never use the tab"
  end

  @tag scenario: "coding-loop/FR-195/S4"
  test "the Never list keeps the person's own acts" do
    [_, never] = Regex.run(~r/## Never (.*?) ## /, flat(@skill))
    items = String.split(never, " - ")

    assert Enum.any?(
             items,
             &(&1 =~
                 "Push, or deploy to production, unless the operator asks for that act in the same message")
           )

    for act <- [
          "accept",
          "reject",
          "seen",
          "resume --scr",
          "resume --budget",
          "resume --rule",
          "run --spend-reserve",
          "scr revert"
        ] do
      assert [item] = Enum.filter(items, &(&1 =~ "`#{act}`")), act
      assert item =~ "except under a standing permission or after a `Yes, run it`"
    end
  end
end
