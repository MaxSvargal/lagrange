defmodule Gatehouse.OpenSpec.SkillChecks do
  @moduledoc """
  The checks a shipped plugin skill runs (`coding-loop/FR-146`, `FR-147`,
  `testing/FR-1566`): its `name` is its directory, its description holds each
  of `phrases:`, its SKILL.md runs under `max_lines:` (200) lines and holds
  each of `markers:`, none of its files holds Cyrillic, and each
  `references/` file it names exists (in the skill named by a leading
  "skill `other`, " when it has one). With `sections:`, each heading is
  present and its section names a `usage-rules` file; with `packages:` (a
  `packages/` directory), every module it names is defined in a package's
  `lib/` or `test_kit/`.
  """

  @usage_rules ~r{usage-rules(?:\.md|/[\w-]+\.md)}
  @module ~r/\b(Lagrange\w*(?:\.[A-Z]\w*)+)/
  # A `references/` file, owned by the skill itself unless a "skill `other`, `" prefix
  # names the skill whose references it points into.
  @reference ~r{(?:skill `([\w-]+)`,? `)?(references/[\w.-]+\.md)}

  defp owner_dir("", skill), do: skill
  defp owner_dir(owner, _skill), do: owner

  @doc "The failures of `skill` under `skills`, each one line naming the skill."
  def failures(skills, skill, opts \\ []) do
    dir = Path.join(skills, skill)
    text = File.read!(Path.join(dir, "SKILL.md"))
    [_, frontmatter | _] = String.split(text, "---\n", parts: 3)
    description = Regex.run(~r/^description: (.+)$/m, frontmatter, capture: :all_but_first)
    lines = length(String.split(text, "\n"))
    max = Keyword.get(opts, :max_lines, 200)

    name =
      if frontmatter =~ ~r/^name: #{Regex.escape(skill)}$/m,
        do: [],
        else: ["#{skill}: name is not #{skill}"]

    phrases =
      for phrase <- Keyword.get(opts, :phrases, []),
          not (List.wrap(description) |> Enum.join() |> String.contains?(phrase)),
          do: "#{skill}: description lacks \"#{phrase}\""

    size = if lines < max, do: [], else: ["#{skill}: #{lines} lines, not under #{max}"]

    cyrillic =
      for file <- Path.wildcard(Path.join(dir, "**/*.md")),
          File.read!(file) =~ ~r/\p{Cyrillic}/u,
          do: "#{skill}: Cyrillic in #{Path.relative_to(file, dir)}"

    markers =
      for marker <- Keyword.get(opts, :markers, []),
          not String.contains?(text, marker),
          do: "#{skill}: no marker `#{marker}`"

    references =
      for [_, owner, ref] <- Regex.scan(@reference, text) |> Enum.uniq(),
          not File.regular?(Path.join([skills, owner_dir(owner, skill), ref])),
          do: "#{skill}: names #{ref}, which does not exist"

    name ++
      phrases ++
      size ++
      cyrillic ++
      markers ++
      references ++
      section_failures(skill, text, Keyword.get(opts, :sections, [])) ++
      module_failures(skill, text, opts[:packages])
  end

  defp section_failures(skill, text, headings) do
    for heading <- headings,
        failure <- section_failure(skill, text, heading),
        do: failure
  end

  defp section_failure(skill, text, heading) do
    case String.split(text, "\n" <> heading <> "\n", parts: 2) do
      [_] ->
        ["#{skill}: no section `#{heading}`"]

      [_, rest] ->
        body = rest |> String.split(~r/^## /m, parts: 2) |> hd()

        if body =~ @usage_rules,
          do: [],
          else: ["#{skill}: section `#{heading}` names no usage-rules file"]
    end
  end

  defp module_failures(_skill, _text, nil), do: []

  defp module_failures(skill, text, packages) do
    defined = defined_modules(packages)

    for module <- @module |> Regex.scan(text, capture: :all_but_first) |> List.flatten(),
        not MapSet.member?(defined, module),
        uniq: true,
        do: "#{skill}: names #{module}, which no package defines"
  end

  defp defined_modules(packages) do
    for file <- Path.wildcard(Path.join(packages, "*/{lib,test_kit}/**/*.ex")),
        [name] <-
          Regex.scan(~r/^\s*defmodule ([A-Z][\w.]*)/m, File.read!(file), capture: :all_but_first),
        into: MapSet.new(),
        do: name
  end
end
