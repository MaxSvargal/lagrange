defmodule Gatehouse.OpenSpec.OrchestratorSkillTest do
  # protects: coding-loop/FR-435 the shipped orchestrator skill reads an idle
  # host first in its cycle and reports the minutes it sat idle.
  use ExUnit.Case, async: true

  @skill Path.expand(
           "../../../priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md",
           __DIR__
         )

  # The numbered steps of the skill's cycle, in order, each on one line.
  defp steps(text) do
    [_, cycle] = String.split(text, "\n## The cycle\n", parts: 2)
    [cycle | _] = String.split(cycle, "\n## ", parts: 2)

    ~r/^\d+\. (.*?)(?=^\d+\. |\n\n|\z)/ms
    |> Regex.scan(cycle, capture: :all_but_first)
    |> Enum.map(fn [step] -> step |> String.split() |> Enum.join(" ") end)
  end

  @tag scenario: "coding-loop/FR-435/S2"
  test "the skill's cycle starts with it" do
    text = File.read!(@skill)
    assert [first | rest] = steps(text)

    assert first =~ "`host_idle`"
    assert first =~ "`answer --cause ID TEXT`"
    assert first =~ "standing grant"
    assert first =~ "question batch"
    refute Enum.any?(rest, &(&1 =~ "`host_idle`"))
    assert Enum.any?(rest, &(&1 =~ "`idle_parked_minutes`"))
  end

  # guards: coding-loop/FR-1900 the skill ships its lessons, a lane brief and
  # the registers, each lesson keeps its why and how, and no file holds a host
  # fact; coding-loop/FR-1901 its cycle checks delivery after a landing.
  @dir Path.dirname(@skill)
  @references ~w(lessons.md lane-brief.md registers.md)

  # The lessons of `path` that miss their bold rule, `Why:` or `How:` line,
  # as "lesson N: ..." findings.
  defp lesson_failures(path) do
    ~r/^(\d+)\. (.*?)(?=^\d+\. |^## |\z)/ms
    |> Regex.scan(File.read!(path), capture: :all_but_first)
    |> Enum.flat_map(fn [number, body] ->
      [
        {not String.starts_with?(body, "**"), "lesson #{number}: no bold rule"},
        {not Regex.match?(~r/^\s*Why: /m, body), "lesson #{number}: no `Why:` line"},
        {not Regex.match?(~r/^\s*How: /m, body), "lesson #{number}: no `How:` line"}
      ]
      |> Enum.filter(&elem(&1, 0))
      |> Enum.map(&elem(&1, 1))
    end)
  end

  # Each IPv4 address or `/home/` path in a file under `dir`, as "FILE: FACT".
  defp host_facts(dir) do
    for path <- Path.wildcard(Path.join(dir, "**/*.md")),
        fact <- Regex.scan(~r/\b\d{1,3}(?:\.\d{1,3}){3}\b|\/home\/\S*/, File.read!(path)),
        do: "#{Path.relative_to(path, dir)}: #{hd(fact)}"
  end

  defp section(text, title) do
    [_, rest] = String.split(text, "\n## #{title}\n", parts: 2)
    rest |> String.split("\n## ", parts: 2) |> hd()
  end

  @tag scenario: "coding-loop/FR-1900/S1"
  test "the references ship and are named" do
    skill = File.read!(@skill)
    start = section(skill, "Start of a session")

    for name <- @references do
      assert File.regular?(Path.join([@dir, "references", name])), name
      assert skill =~ "references/#{name}"
    end

    assert start =~ "references/lessons.md"
    assert start =~ "references/registers.md"

    lessons = Path.join(@dir, "references/lessons.md")
    assert lesson_failures(lessons) == []
    assert length(Regex.scan(~r/^\d+\. \*\*/m, File.read!(lessons))) >= 27

    learning = lessons |> File.read!() |> section("Keep learning")
    assert learning =~ "mix lagrange.lessons"
    assert learning =~ "The bar"
    assert learning =~ "becomes a draft for the code"

    brief = File.read!(Path.join(@dir, "references/lane-brief.md"))
    assert [template] = Regex.run(~r/<<'EOF'\n(.*?)\nEOF\n/s, brief, capture: :all_but_first)
    last = template |> String.split("\n") |> List.last()
    assert last =~ "DONE"
    assert last =~ "FAILED"

    assert host_facts(@dir) == []
  end

  @tag scenario: "coding-loop/FR-1900/S2"
  @tag tmp_dir: true
  test "every lesson has its why and how", %{tmp_dir: tmp} do
    text = File.read!(Path.join(@dir, "references/lessons.md"))
    copy = Path.join(tmp, "lessons.md")

    [three] = Regex.run(~r/^3\. .*?(?=^4\. )/ms, text)
    File.write!(copy, String.replace(text, three, Regex.replace(~r/^\s*Why: .*\n/m, three, "")))
    assert lesson_failures(copy) == ["lesson 3: no `Why:` line"]

    # Oracle: a check that looks only for `Why:` passes a lesson with no `How:`.
    [five] = Regex.run(~r/^5\. .*?(?=^## )/ms, text)
    File.write!(copy, String.replace(text, five, Regex.replace(~r/^\s*How: .*\n/m, five, "")))
    assert lesson_failures(copy) == ["lesson 5: no `How:` line"]
  end

  @tag scenario: "coding-loop/FR-1900/S3"
  @tag tmp_dir: true
  test "no host facts", %{tmp_dir: tmp} do
    brief = File.read!(Path.join(@dir, "references/lane-brief.md"))
    File.mkdir_p!(Path.join(tmp, "references"))

    File.write!(
      Path.join(tmp, "references/lane-brief.md"),
      brief <> "ssh admin@203.0.113.7 'cd app && mix test'\n"
    )

    assert host_facts(tmp) == ["references/lane-brief.md: 203.0.113.7"]
  end

  @tag scenario: "coding-loop/FR-1901/S1"
  test "the cycle names the delivery check" do
    text = File.read!(@skill)
    delivery = section(text, "Delivery and effect")

    assert delivery =~ "**Pins.**"
    assert delivery =~ "pin"
    assert [step] = Enum.filter(steps(text), &(&1 =~ "proactive pass"))
    assert step =~ "delivery check"
    assert step =~ "\"Delivery and effect\""
    assert section(text, "Decide or ask") =~ "Bugs are fixed, never asked about."
  end
end
