defmodule Gatehouse.Registries.TestSubjects do
  @moduledoc """
  The modules test files name (`testing/FR-307`): a module of the
  repository's own namespaces a test calls, or a `describe` naming `A.B`
  or `A.B.f/1`. A named module no source defines and that does not load is
  a deleted subject; a `describe` name may be the last segments of one.

  Settings: `tests:` (default each package's `test/**/*_test.exs`) and
  `sources:` (default each package's `lib/`, `dev/`, `test/` and `priv/`).
  """
  @behaviour Gatehouse.Registries

  alias Gatehouse.Registries
  alias Gatehouse.Registries.Source

  @describe ~r/^((?:[A-Z]\w*\.)*[A-Z]\w*)(\.[a-z_]\w*[?!]?\/\d+)?(?:\s|$)/

  @impl true
  def name, do: "tests"

  @impl true
  def checks, do: [:undeclared]

  @impl true
  def words, do: {"compiled", "named"}

  @impl true
  def used(context) do
    namespaces = context |> defined() |> MapSet.new(&(&1 |> String.split(".") |> hd()))
    default = Enum.map(context.roots, &"#{&1}/test/**/*_test.exs")

    Registries.group(
      for {file, facts} <-
            Source.files(context.root, Keyword.get(context.settings, :tests, default)),
          {subject, line} <- called(facts, namespaces) ++ described(facts),
          do: {subject, Registries.at(file, line, context)}
    )
  end

  defp called(facts, namespaces) do
    for {_, module, _, _, line} <- facts.calls,
        is_atom(module) and module not in [nil, Source.dynamic()],
        "Elixir." <> name <- [Atom.to_string(module)],
        name |> String.split(".") |> hd() |> then(&(&1 in namespaces)),
        uniq: true,
        do: {name, line}
  end

  defp described(facts) do
    for {_, nil, :describe, [text | _], line} <- facts.calls,
        is_binary(text),
        [_, module | function] <- [Regex.run(@describe, text)],
        String.contains?(module, ".") or function != [],
        do: {module, line}
  end

  @impl true
  def declared(context) do
    defined = MapSet.new(defined(context))

    for {subject, locations} <- used(context),
        subject in defined or Enum.any?(defined, &String.ends_with?(&1, "." <> subject)) or
          loaded?(subject),
        into: %{},
        do: {subject, locations}
  end

  defp loaded?(name) do
    "Elixir." |> Kernel.<>(name) |> String.to_existing_atom() |> Code.ensure_loaded?()
  rescue
    ArgumentError -> false
  end

  defp defined(context) do
    default =
      Enum.flat_map(
        context.roots,
        &["#{&1}/{lib,test_kit,dev,test}/**/*.{ex,exs}", "#{&1}/priv/**/*.exs"]
      )

    for {_, facts} <- Source.files(context.root, Keyword.get(context.settings, :sources, default)),
        module <- facts.modules,
        is_atom(module),
        uniq: true,
        do: inspect(module)
  end
end
