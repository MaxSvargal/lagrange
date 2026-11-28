defmodule Gatehouse.DeadPaths do
  @moduledoc """
  Every path and glob a gate's configuration names matches a file
  (`testing/FR-924`). A dead entry leaves its check reading nothing and
  passing. Each gate step's `paths:` count as well, and an extension adds its
  section's keys through `c:Gatehouse.Config.Section.paths/0`.
  """

  @behaviour Gatehouse.Check

  alias Gatehouse.{Bookkeeping, Config, Finding, Gates, Memory, SourceCache, SourceRules}

  @gates [:precommit, :prepush]
  @keys [
    [:table],
    [:codemap, :doc],
    [:codemap, :packages],
    [:codemap, :layers],
    [:docs, :paths],
    [:docs, :count],
    [:docs, :bytes],
    [:docs, :unenforced],
    [:docs, :links],
    [:tests, :sources],
    [:tests, :tests],
    [:tests, :globals],
    [:tests, :rule_tests],
    [:bookkeeping, :kinds],
    [:bookkeeping, :hints],
    [:compile_connected, :baseline],
    [:memory, :baseline],
    [:step_inputs, :baseline],
    [:boundary, :baseline],
    [:boundary, :apps],
    [:boundary, :exemptions],
    [:boundary, :roots],
    [:package_surface, :packages],
    [:package_surface, :consumers],
    [:package_surface, :os_env_exempt],
    [:registries, :baseline],
    [:shell, :operator],
    [:shell, :scripts],
    [:shell, :accounts],
    [:sobelow, :projects],
    [:source_rules, :lib],
    [:source_rules, :tests],
    [:source_rules, :seams],
    [:source_rules, :hygiene, :projects],
    [:source_rules, :hygiene, :clock],
    [:source_rules, :hygiene, :practices],
    [:graph, :root],
    [:graph, :contexts],
    [:graph, :baseline],
    [:graph, :ceilings],
    [:complexity, :packages]
  ]

  @impl true
  def findings(root) do
    config = Config.read(root)

    SourceCache.memoized(fn _memo ->
      for {owner, entry} <- Enum.uniq(entries(config)),
          not live?(root, entry) do
        %Finding{
          rule: "dead_path",
          file: Path.basename(Config.path(root)),
          message: "#{owner} names `#{entry}`, which matches nothing; fix the entry or remove it"
        }
      end
    end) ++ stale_memory(root, config)
  end

  # A `memory:` row naming no gate step is a stale row (`testing/FR-930`).
  defp stale_memory(root, config) do
    with path when is_binary(path) <- get_in(config, [:memory, :baseline]),
         {:ok, text} <- File.read(Path.join(root, path)) do
      for {line, name} <- Memory.stale(text, Memory.steps(config)),
          do: %Finding{
            rule: "stale_row",
            file: path,
            line: line,
            message: "`#{name}` names no gate step; `mix gatehouse.memory --write` drops it"
          }
    else
      _ -> []
    end
  end

  defp live?(root, entry) do
    entry |> alternatives() |> Enum.any?(&(SourceRules.walk(root, &1) != []))
  end

  # ⚠️ A step's `{a,b/c}` is good to `Gatehouse.Glob` and refused by `:filelib`, which walks it.
  defp alternatives(entry) do
    case Regex.run(~r/^(.*?)\{([^{}]*)\}(.*)$/s, entry) do
      [_, head, options, tail] ->
        options |> String.split(",") |> Enum.flat_map(&alternatives(head <> &1 <> tail))

      nil ->
        [entry]
    end
  end

  @doc false
  def entries(config), do: section_entries(config) ++ step_entries(config)

  defp section_entries(config) do
    entries =
      for key <- @keys ++ extension_keys(config),
          entry <- named(get_in(config, key)),
          do: {Enum.join(key, "."), entry}

    Enum.reject(entries, &(&1 in default_kinds()))
  end

  # The installer writes these for ratchets a new project has yet to grow.
  defp default_kinds do
    for {_kind, globs} <- Bookkeeping.default_kinds(),
        glob <- globs,
        do: {"bookkeeping.kinds", glob}
  end

  defp extension_keys(config) do
    for extension <- Keyword.get(config, :extensions, []),
        Code.ensure_loaded?(extension),
        function_exported?(extension, :paths, 0),
        path <- extension.paths(),
        do: [extension.key() | path]
  end

  defp step_entries(config) do
    for gate <- @gates,
        %{name: name, paths: [_ | _] = paths} <- Gates.steps(gate, config),
        entry <- paths,
        do: {"step #{name}", entry}
  end

  defp named(value) when is_binary(value), do: [value]
  defp named(value) when is_list(value), do: Enum.flat_map(value, &named/1)
  defp named({_kind, value}), do: named(value)
  defp named(%{} = hints), do: hints |> Map.keys() |> named()
  defp named(_other), do: []
end
