defmodule Gatehouse.Registries do
  @moduledoc """
  Declared registry keys against the keys code uses (`testing/FR-307`).
  Each adapter returns the keys its registry declares and the keys code
  uses, each with its locations; a key declared and never used, used and
  never declared, or in an adapter's own conflict fails unless the
  baseline holds its row. A baseline row that matches nothing fails.
  `write/1` writes the first baseline and afterwards only removes rows.

  The `registries:` section of `.gatehouse.exs`: `baseline:` (default
  `registries.baseline`), `roots:` (the package directories, default
  `packages/*`), `adapters:`, and one keyword per adapter name.
  """

  alias Gatehouse.{Config, SourceCache}

  @type location :: %{file: String.t(), line: pos_integer() | nil, owner: String.t()}
  @type keys :: %{optional(String.t() | :dynamic) => [location()]}
  @type context :: %{root: Path.t(), roots: [String.t()], settings: keyword()}
  @type row :: %{adapter: String.t(), kind: String.t(), key: String.t(), message: String.t()}

  @callback name() :: String.t()
  @callback words() :: {declared :: String.t(), used :: String.t()}
  @callback declared(context()) :: keys()
  @callback used(context()) :: keys()
  @callback conflicts(context(), declared :: keys(), used :: keys()) :: [row()]
  @callback unverified(context()) :: String.t() | nil
  @callback checks() :: [:unused | :undeclared]

  @optional_callbacks conflicts: 3, unverified: 1, checks: 0

  defp settings(root) do
    defaults = [
      baseline: "registries.baseline",
      roots: "packages/*",
      adapters: [
        Gatehouse.Registries.Queues,
        Gatehouse.Registries.ConfigKeys,
        Gatehouse.Registries.EnvVars,
        Gatehouse.Registries.TestSubjects
      ]
    ]

    section = Config.section(:registries, root)
    {own, adapters} = Keyword.split(section, Keyword.keys(defaults))
    {Keyword.merge(defaults, own), adapters}
  end

  @doc "The rows every adapter finds under `root`, and the dynamic reads it could not key."
  @spec rows(Path.t()) :: {[row()], [String.t()], [String.t()]}
  def rows(root) do
    SourceCache.memoized(fn _memo ->
      {settings, sections} = settings(root)

      roots =
        for dir <- root |> Path.join(settings[:roots]) |> Path.wildcard() |> Enum.sort(),
            File.dir?(dir),
            do: Path.relative_to(dir, root)

      result =
        Enum.reduce(settings[:adapters], {[], [], []}, fn adapter, {rows, dynamic, reported} ->
          context = %{
            root: root,
            roots: roots,
            settings:
              Enum.find_value(sections, [], fn {key, value} ->
                if Atom.to_string(key) == adapter.name(), do: value
              end)
          }

          {found, reads, unverified} = adapter_rows(adapter, context)
          {rows ++ found, dynamic ++ reads, reported ++ unverified}
        end)

      SourceCache.save()
      result
    end)
  end

  defp adapter_rows(adapter, context) do
    declared = adapter.declared(context)
    {dynamic, used} = Map.pop(adapter.used(context), :dynamic, [])
    {declared_word, used_word} = adapter.words()
    name = adapter.name()
    checks = optional(adapter, :checks, [], [:unused, :undeclared])
    unused = missing(:unused in checks, name, "unused", declared, used, adapter.words())

    undeclared =
      missing(
        :undeclared in checks,
        name,
        "undeclared",
        used,
        declared,
        {used_word, declared_word}
      )

    conflicts = optional(adapter, :conflicts, [context, declared, used], [])
    reads = computed(name, dynamic)

    case optional(adapter, :unverified, [context], nil) do
      reason when is_binary(reason) ->
        {undeclared ++ conflicts, reads,
         Enum.map(unused, &"#{&1.message} (unverified: #{reason})")}

      _ ->
        {unused ++ undeclared ++ conflicts, reads, []}
    end
  end

  defp optional(adapter, fun, args, default) do
    if function_exported?(adapter, fun, length(args)),
      do: apply(adapter, fun, args),
      else: default
  end

  defp computed(_name, []), do: []

  defp computed(name, dynamic),
    do: [
      "#{name}: #{length(dynamic)} computed keys not checked: #{Enum.map_join(dynamic, ", ", &where/1)}"
    ]

  defp missing(false, _name, _kind, _keys, _other, _words), do: []

  defp missing(true, name, kind, keys, other, {word, never}) do
    for {key, [at | _]} <- Enum.sort(keys),
        not Map.has_key?(other, key),
        do: row(name, kind, key, "#{key} #{word} at #{where(at)}, never #{never}")
  end

  @doc "A row of `adapter` of `kind` for `key`."
  @spec row(String.t(), String.t(), String.t(), String.t()) :: row()
  def row(adapter, kind, key, message),
    do: %{adapter: adapter, kind: kind, key: key, message: "#{adapter}: #{message}"}

  @doc "`location` as `file:line`."
  def where(%{file: file, line: nil}), do: file
  def where(%{file: file, line: line}), do: "#{file}:#{line}"

  @doc "`{failing, reported}` lines under `root`: rows outside the baseline and stale baseline rows fail."
  @spec check(Path.t()) :: {[String.t()], [String.t()]}
  def check(root) do
    {rows, dynamic, unverified} = rows(root)
    {settings, _} = settings(root)
    baseline = baseline(root, settings[:baseline])
    current = MapSet.new(rows, &id/1)

    fresh = for row <- rows, id(row) not in baseline, do: row.message

    stale =
      for {id, line} <- Enum.with_index(baseline, 1),
          id not in current,
          do: "#{settings[:baseline]}:#{line}: #{id} matches nothing; remove the row"

    {fresh ++ stale, unverified ++ dynamic}
  end

  @doc "Writes the baseline under `root`: every row when it is absent, else its rows that still match. Returns the path written, if any."
  @spec write(Path.t()) :: [String.t()]
  def write(root) do
    {rows, _, _} = rows(root)
    {settings, _} = settings(root)
    path = settings[:baseline]
    current = rows |> Enum.map(&id/1) |> Enum.uniq()
    existing = baseline(root, path)

    kept =
      if File.regular?(Path.join(root, path)),
        do: Enum.filter(existing, &(&1 in current)),
        else: current

    if kept == existing and File.regular?(Path.join(root, path)) do
      []
    else
      File.write!(Path.join(root, path), Enum.map_join(Enum.sort(kept), &(&1 <> "\n")))
      [path]
    end
  end

  defp id(row), do: "#{row.adapter} #{row.kind} #{row.key}"

  defp baseline(root, path) do
    case File.read(Path.join(root, path)) do
      {:ok, text} ->
        text |> String.split("\n") |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))

      {:error, _} ->
        []
    end
  end

  @doc "The package directory among `roots` that holds `file`, else `.`."
  @spec owner(String.t(), [String.t()]) :: String.t()
  def owner(file, roots), do: Enum.find(roots, ".", &String.starts_with?(file, &1 <> "/"))

  @doc "A location in `file` at `line`, owned by its package."
  @spec at(String.t(), pos_integer() | nil, context()) :: location()
  def at(file, line, context), do: %{file: file, line: line, owner: owner(file, context.roots)}

  @doc "`pairs` of `{key, location}` grouped by key, locations in order."
  @spec group([{String.t() | :dynamic, location()}]) :: keys()
  def group(pairs), do: Enum.group_by(pairs, &elem(&1, 0), &elem(&1, 1))
end
