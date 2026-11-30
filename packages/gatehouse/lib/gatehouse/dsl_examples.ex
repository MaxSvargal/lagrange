defmodule Gatehouse.DslExamples do
  @moduledoc """
  Every section and entity of a package's public Spark extension carries a
  non-empty `examples:` (`verification/FR-1249`), which the generated DSL
  docs show under it. An extension marked `@moduledoc tier: :internal` is
  exempt, unless a DSL module that is not names it under
  `default_extensions:`.

  The `dsl_examples:` section of `.gatehouse.exs`: `projects:`, globs of the
  project directories, each compiled under its directory's name; the project
  itself by default.
  """
  @moduledoc tier: :internal

  @behaviour Gatehouse.Check

  alias Gatehouse.{CompiledApps, Config, Finding}

  @impl true
  def findings(root) do
    globs = :dsl_examples |> Config.section(root) |> Keyword.validate!(projects: [])

    apps = CompiledApps.list(root, globs[:projects])
    public = apps |> Enum.flat_map(& &1.beams) |> named()
    Enum.flat_map(apps, &check(&1.dir, &1.beams, public))
  end

  @doc "The extensions the DSL modules of `beams` that are not internal name by default."
  @spec named([Path.t()]) :: [module()]
  def named(beams) do
    for beam <- beams,
        extensions = defaults(beam),
        extensions != [],
        not internal?(beam),
        extension <- extensions,
        uniq: true,
        do: extension
  end

  defp defaults(beam) do
    case :beam_lib.chunks(String.to_charlist(beam), [:attributes]) do
      {:ok, {_module, [attributes: attributes]}} ->
        attributes |> Keyword.get_values(:spark_default_extensions) |> List.flatten()

      _ ->
        []
    end
  end

  @doc """
  The findings of `package`, whose compiled modules are `beams`; an extension
  of `public` is read whatever its tier.
  """
  @spec check(String.t(), [Path.t()], [module()]) :: [Finding.t()]
  def check(package, beams, public \\ []) do
    for beam <- beams,
        extension <- extension(beam, public),
        {kind, path} <- bare(extension),
        do: %Finding{
          rule: "dsl_examples",
          file: package,
          message: "#{inspect(extension)}: #{kind} #{Enum.join(path, ".")} has no `examples:`"
        }
  end

  defp extension(beam, public) do
    with {:ok, {module, [attributes: attributes]}} <-
           :beam_lib.chunks(String.to_charlist(beam), [:attributes]),
         true <- Spark.Dsl.Extension in List.flatten(Keyword.get_values(attributes, :behaviour)),
         true <- module in public or not internal?(beam),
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
