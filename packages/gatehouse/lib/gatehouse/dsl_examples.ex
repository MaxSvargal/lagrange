defmodule Gatehouse.DslExamples do
  @moduledoc """
  Every section and entity of a package's public Spark extension carries a
  non-empty `examples:` (`verification/FR-1249`), which the generated DSL
  docs show under it. An extension marked `@moduledoc tier: :internal` is
  exempt.

  The `dsl_examples:` section of `.gatehouse.exs`: `projects:`, globs of the
  project directories, each compiled under its directory's name; the project
  itself by default.
  """
  @moduledoc tier: :internal

  @behaviour Gatehouse.Check

  alias Gatehouse.{Config, Finding}

  @impl true
  def findings(root) do
    globs = :dsl_examples |> Config.section(root) |> Keyword.validate!(projects: [])

    for {name, app} <- projects(root, globs[:projects]),
        beams = Path.wildcard(Path.join([Mix.Project.build_path(), "lib", app, "ebin/*.beam"])),
        finding <- check(name, beams),
        do: finding
  end

  defp projects(_root, []) do
    app = to_string(Mix.Project.config()[:app])
    [{app, app}]
  end

  defp projects(root, globs) do
    for glob <- globs,
        dir <- Path.wildcard(Path.join(root, glob)),
        File.regular?(Path.join(dir, "mix.exs")),
        do: {Path.relative_to(dir, root), Path.basename(dir)}
  end

  @doc "The findings of `package`, whose compiled modules are `beams`."
  @spec check(String.t(), [Path.t()]) :: [Finding.t()]
  def check(package, beams) do
    for beam <- beams,
        extension <- extension(beam),
        {kind, path} <- bare(extension),
        do: %Finding{
          rule: "dsl_examples",
          file: package,
          message: "#{inspect(extension)}: #{kind} #{Enum.join(path, ".")} has no `examples:`"
        }
  end

  defp extension(beam) do
    with {:ok, {module, [attributes: attributes]}} <-
           :beam_lib.chunks(String.to_charlist(beam), [:attributes]),
         true <- Spark.Dsl.Extension in List.flatten(Keyword.get_values(attributes, :behaviour)),
         false <- internal?(beam),
         true <- Code.ensure_loaded?(module) do
      [module]
    else
      _ -> []
    end
  end

  defp internal?(beam) do
    with {:ok, {_module, [{~c"Docs", docs}]}} <-
           :beam_lib.chunks(String.to_charlist(beam), [~c"Docs"]),
         {:docs_v1, _, _, _, _, %{tier: :internal}, _} <- :erlang.binary_to_term(docs) do
      true
    else
      _ -> false
    end
  end

  defp bare(extension) do
    patches =
      for %{section_path: path, entity: entity} <- extension.dsl_patches(),
          found <- entity(entity, path),
          do: found

    Enum.flat_map(extension.sections(), &section(&1, [])) ++ patches
  end

  # A top-level section writes nothing of its own: its entities stand in the module's body.
  defp section(section, above) do
    path = above ++ [section.name]
    own = if blank?(section) and not section.top_level?, do: [{:section, path}], else: []

    own ++
      Enum.flat_map(section.sections, &section(&1, path)) ++
      Enum.flat_map(section.entities, &entity(&1, path))
  end

  defp entity(entity, above) do
    path = above ++ [entity.name]
    own = if blank?(entity), do: [{:entity, path}], else: []
    nested = for {_field, entities} <- entity.entities || [], nested <- entities, do: nested
    own ++ Enum.flat_map(nested, &entity(&1, path))
  end

  defp blank?(%{examples: examples}),
    do: Enum.all?(examples || [], &(&1 |> text() |> String.trim() == ""))

  # An example is text, or `{title, text}`.
  defp text({_title, text}), do: text
  defp text(text), do: text
end
