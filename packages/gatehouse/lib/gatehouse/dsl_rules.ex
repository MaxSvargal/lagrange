defmodule Gatehouse.DslRules do
  @moduledoc """
  The part of a package's `usage-rules.md` written from its Spark
  extensions (`verification/FR-1250`): each section and entity with the
  first sentence of its description and its examples, between
  `<!-- dsl:start ... -->` and `<!-- dsl:end -->`. `mix gatehouse.dsl_rules
  --write`, the step's fix, regenerates it; every byte outside the markers
  is kept.

  The `dsl_rules:` section of `.gatehouse.exs`: `projects:`, globs of the
  project directories, the project itself by default.
  """
  @moduledoc tier: :internal

  @behaviour Gatehouse.Check

  alias Gatehouse.{CompiledApps, Config, Finding}

  @start "<!-- dsl:start: written by `mix gatehouse.dsl_rules --write`; edit the extension's docs -->"
  @end_mark "<!-- dsl:end -->"
  # Requirement ids are the source's, not a reader's of the rules.
  @ids ~r/\s*\((?:`[a-z0-9-]+\/FR-\d+(?:\/S\d+)?`(?:,\s*|\s+(?:and|to)\s+)?)+\)/
  @part ~r/<!-- dsl:start.*?<!-- dsl:end -->\n?/s

  @impl true
  def findings(root), do: check(root, packages(root))

  @doc "Each project with its Spark extensions, `{dir, extensions}`."
  @spec packages(Path.t()) :: [{String.t(), [module()]}]
  def packages(root) do
    globs = :dsl_rules |> Config.section(root) |> Keyword.validate!(projects: [])

    for app <- CompiledApps.list(root, globs[:projects]),
        do: {app.dir, Enum.flat_map(app.beams, &extension/1)}
  end

  defp extension(beam) do
    with {:ok, {module, [attributes: attributes]}} <-
           :beam_lib.chunks(String.to_charlist(beam), [:attributes]),
         true <- Spark.Dsl.Extension in List.flatten(Keyword.get_values(attributes, :behaviour)),
         true <- Code.ensure_loaded?(module) do
      [module]
    else
      _ -> []
    end
  end

  @doc "A finding for each package of `packages` whose part a write would change."
  @spec check(Path.t(), [{String.t(), [module()]}]) :: [Finding.t()]
  def check(root, packages) do
    for {dir, rel, _text, _new} <- stale(root, packages) do
      %Finding{
        rule: "dsl_rules",
        file: rel,
        message:
          "the part written from the Spark extensions of #{dir} lags their docs; run " <>
            "`mix gatehouse.dsl_rules --write`"
      }
    end
  end

  @doc "Writes each lagging part and returns the files written."
  @spec write(Path.t(), [{String.t(), [module()]}]) :: [String.t()]
  def write(root, packages) do
    for {_dir, rel, _text, new} <- stale(root, packages) do
      File.write!(Path.join(root, rel), new)
      rel
    end
  end

  defp stale(root, packages) do
    for {dir, [_ | _] = extensions} <- packages,
        rel = Path.join(dir, "usage-rules.md"),
        {:ok, text} <- [File.read(Path.join(root, rel))],
        new = replace(text, part(extensions)),
        new != text,
        do: {dir, rel, text, new}
  end

  defp replace(text, part) do
    if Regex.match?(@part, text),
      do: Regex.replace(@part, text, fn _old -> part end, global: false),
      else: String.trim_trailing(text, "\n") <> "\n\n" <> part
  end

  @doc "The generated part of a package with `extensions`, its markers included."
  @spec part([module()]) :: String.t()
  def part(extensions) do
    body = extensions |> Enum.sort_by(&inspect/1) |> Enum.map(&extension_text/1)
    Enum.join([@start, "## DSL reference" | body] ++ [@end_mark], "\n\n") <> "\n"
  end

  defp extension_text(extension) do
    entries = Enum.flat_map(extension.sections(), &section(&1, [])) ++ patches(extension)

    Enum.join(["### `#{inspect(extension)}`" | Enum.map(entries, &entry/1)], "\n\n")
  end

  defp patches(extension) do
    for %{section_path: path, entity: entity} <- extension.dsl_patches(),
        entry <- entity(entity, path),
        do: entry
  end

  defp section(section, above) do
    path = above ++ [section.name]

    [{path, section}] ++
      Enum.flat_map(section.sections, &section(&1, path)) ++
      Enum.flat_map(section.entities, &entity(&1, path))
  end

  defp entity(entity, above) do
    path = above ++ [entity.name]
    nested = for {_field, entities} <- entity.entities || [], nested <- entities, do: nested
    [{path, entity} | Enum.flat_map(nested, &entity(&1, path))]
  end

  defp entry({path, %{describe: describe, examples: examples}}) do
    name = "`#{Enum.join(path, ".")}`"
    line = if about = first_sentence(describe), do: "#{name}: #{about}", else: name
    Enum.join([line | Enum.map(examples || [], &example/1)], "\n\n")
  end

  defp first_sentence(describe) do
    text =
      (describe || "")
      |> String.replace(@ids, "")
      |> String.replace(~r/\s+/, " ")
      |> String.trim()

    case Regex.run(~r/\A.*?\.(?=\s|\z)/, text) do
      [sentence] -> sentence
      nil -> if text != "", do: text
    end
  end

  defp example({_title, text}), do: example(text)
  defp example(text), do: "```elixir\n#{String.trim(text)}\n```"
end
