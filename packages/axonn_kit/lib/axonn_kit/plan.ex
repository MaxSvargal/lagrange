defmodule AxonnKit.Plan do
  @moduledoc """
  `.axonn/plan.json`: the entities, pages, operations and items an
  application is built from, merged by key (`design/FR-329`).
  """

  @path ".axonn/plan.json"
  @keys %{entities: "name", pages: "path", operations: "slug"}
  @order ~w(version render entities pages operations items skipped)
  @first ~w(name slug path item entity kind table type source)

  defstruct version: 1,
            render: "static",
            entities: [],
            pages: [],
            operations: [],
            items: [],
            skipped: []

  @type entry :: %{String.t() => term()}
  @type t :: %__MODULE__{
          version: pos_integer(),
          render: String.t(),
          entities: [entry()],
          pages: [entry()],
          operations: [entry()],
          items: [String.t()],
          skipped: [entry()]
        }

  @doc "Where an application keeps its plan."
  def path, do: @path

  @doc "A plan from its JSON object, string-keyed as `decode!/1` reads it."
  def new(map) when is_map(map) do
    map = stringify(map)

    %__MODULE__{
      version: Map.get(map, "version", 1),
      render: Map.get(map, "render", "static"),
      entities: Map.get(map, "entities", []),
      pages: Map.get(map, "pages", []),
      operations: Map.get(map, "operations", []),
      items: Map.get(map, "items", []),
      skipped: Map.get(map, "skipped", [])
    }
  end

  def decode!(json) when is_binary(json), do: json |> JSON.decode!() |> new()

  @doc "The plan as JSON, one entry per line block, keys in a fixed order."
  def encode(%__MODULE__{} = plan) do
    plan |> to_map() |> pretty(0) |> IO.iodata_to_binary() |> Kernel.<>("\n")
  end

  def to_map(%__MODULE__{} = plan) do
    plan |> Map.from_struct() |> Map.new(fn {key, value} -> {Atom.to_string(key), value} end)
  end

  @doc """
  The plan derived from the design, laid over the recorded one. An entry the
  recorded plan marks `"source": "agent"` is kept as recorded; a design entry
  the design no longer names is dropped; a recorded `table` is never derived
  again.
  """
  def merge(nil, %__MODULE__{} = derived), do: derived

  def merge(%__MODULE__{} = recorded, %__MODULE__{} = derived) do
    merged =
      for {field, key} <- @keys, into: %{} do
        {field, merge_entries(Map.fetch!(recorded, field), Map.fetch!(derived, field), key)}
      end

    struct(derived, Map.put(merged, :items, Enum.uniq(derived.items ++ recorded.items)))
  end

  defp merge_entries(recorded, derived, key) do
    by_key = Map.new(recorded, &{&1[key], &1})

    from_design =
      Enum.map(derived, fn entry ->
        case by_key[entry[key]] do
          %{"source" => "agent"} = kept -> kept
          nil -> entry
          old -> keep_table(entry, old)
        end
      end)

    named = MapSet.new(derived, & &1[key])
    from_agent = Enum.filter(recorded, &(&1["source"] == "agent" and &1[key] not in named))
    from_design ++ from_agent
  end

  defp keep_table(entry, %{"table" => table}) when is_binary(table),
    do: Map.put(entry, "table", table)

  defp keep_table(entry, _old), do: entry

  @doc "Adds the Planner's entries, each marked `\"source\": \"agent\"`."
  def patch(%__MODULE__{} = plan, patch) when is_map(patch) do
    patch = stringify(patch)

    plan =
      Enum.reduce(@keys, plan, fn {field, key}, plan ->
        entries =
          patch
          |> Map.get(Atom.to_string(field), [])
          |> Enum.map(&Map.put(&1, "source", "agent"))

        Map.update!(plan, field, &upsert(&1, entries, key))
      end)

    %{plan | items: Enum.uniq(plan.items ++ Map.get(patch, "items", []))}
  end

  defp upsert(entries, [], _key), do: entries

  defp upsert(entries, [entry | rest], key) do
    index = Enum.find_index(entries, &(&1[key] == entry[key]))

    entries
    |> then(&if(index, do: List.replace_at(&1, index, entry), else: &1 ++ [entry]))
    |> upsert(rest, key)
  end

  @doc "The entities each with its recorded or derived `table`."
  def with_tables(%__MODULE__{} = plan) do
    %{
      plan
      | entities:
          Enum.map(plan.entities, &Map.put_new(&1, "table", AxonnKit.Naming.table(&1["name"])))
    }
  end

  @doc """
  Records `items` the catalog does not hold as skipped, each with the line of
  `encode/1` that names it.
  """
  def skip(%__MODULE__{} = plan, known) do
    unknown = Enum.reject(plan.items, &(&1 in known))
    lines = plan |> Map.put(:skipped, []) |> encode() |> String.split("\n")

    skipped =
      for item <- unknown do
        %{
          "item" => item,
          "line" => item_line(lines, item),
          "reason" => "the catalog has no item #{inspect(item)}, so nothing was installed for it"
        }
      end

    %{plan | skipped: skipped}
  end

  defp item_line(lines, item) do
    start = Enum.find_index(lines, &String.starts_with?(&1, ~s(  "items": ))) || 0

    lines
    |> Enum.drop(start)
    |> Enum.find_index(&(&1 |> String.trim() |> String.trim_trailing(",") == JSON.encode!(item)))
    |> case do
      nil -> start + 1
      offset -> start + offset + 1
    end
  end

  @doc "The tree a plan builds, as `path => contents` (`design/FR-330`)."
  def render(%__MODULE__{} = plan, opts) do
    AxonnKit.Build.files(with_tables(plan), opts)
  end

  defp stringify(map) when is_map(map),
    do: Map.new(map, fn {key, value} -> {to_string(key), stringify(value)} end)

  defp stringify(list) when is_list(list), do: Enum.map(list, &stringify/1)

  defp stringify(atom) when is_atom(atom) and atom not in [nil, true, false],
    do: Atom.to_string(atom)

  defp stringify(other), do: other

  defp pretty(map, _depth) when is_map(map) and map_size(map) == 0, do: "{}"

  defp pretty(map, depth) when is_map(map) do
    pad = String.duplicate("  ", depth + 1)

    entries =
      map
      |> Enum.sort_by(fn {key, _value} -> rank(key) end)
      |> Enum.map(fn {key, value} -> [pad, JSON.encode!(key), ": ", pretty(value, depth + 1)] end)
      |> Enum.intersperse(",\n")

    ["{\n", entries, "\n", String.duplicate("  ", depth), "}"]
  end

  defp pretty([], _depth), do: "[]"

  defp pretty(list, depth) when is_list(list) do
    pad = String.duplicate("  ", depth + 1)

    entries =
      list
      |> Enum.map(&[pad, pretty(&1, depth + 1)])
      |> Enum.intersperse(",\n")

    ["[\n", entries, "\n", String.duplicate("  ", depth), "]"]
  end

  defp pretty(scalar, _depth), do: JSON.encode!(scalar)

  defp rank(key) do
    cond do
      index = Enum.find_index(@order, &(&1 == key)) -> {0, index, key}
      index = Enum.find_index(@first, &(&1 == key)) -> {1, index, key}
      true -> {2, 0, key}
    end
  end
end
