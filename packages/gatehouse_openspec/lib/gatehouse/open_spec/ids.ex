defmodule Gatehouse.OpenSpec.Ids do
  @moduledoc """
  A requirement id claimed twice across the tree. `openspec validate` grades
  one change at a time and matches by title, so two changes can ADD one id
  under different titles and both validate clean. A heading's id is read in
  backticks anywhere in its title, or bare at its start
  (`verification/FR-999`). The five shapes:

  * claimed by more than one in-flight change;
  * ADDED by a change under an id a spec already holds (a MODIFIED block is
    what replaces);
  * MODIFIED or REMOVED under a capability that does not hold the id (a
    prefix names a namespace, not a directory);
  * held twice inside one spec;
  * held by two spec files, reported once as this shape.

  Who renumbers and the advisory empty tree: `collisions/1`.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.Tree

  @section ~r/^\#\#\s+(?<verb>ADDED|MODIFIED|REMOVED|RENAMED)\s+Requirements/
  @requirement ~r/^\#\#\#\s+Requirement:\s+(?<title>.+?)\s*$/
  @id_source "[A-Za-z0-9-]+/FR-[0-9a-z]+|[0-9]{3}-FR-[0-9a-z]+"
  @id ~r/`(?<id>#{@id_source})`/
  @leading ~r/\A(?<id>#{@id_source})(?=\s|\z)/
  @scenario ~r/\{#((?:#{@id_source})\/S[0-9a-z]+)\}/

  @impl true
  def findings(root), do: root |> Tree.load() |> tree_findings()

  @doc "The collisions of an already read `tree`, as findings."
  @spec tree_findings(Tree.t()) :: [Finding.t()]
  def tree_findings(%Tree{} = tree) do
    read_none(tree) ++ collision_findings(tree)
  end

  defp read_none(tree) do
    if map_size(held_ids(tree)) == 0 and map_size(claimed_ids(tree)) == 0,
      do: [
        %Finding{
          rule: "requirement ids",
          file: Path.join(tree.dir, "specs"),
          advisory: true,
          message: "read 0 requirements: no spec or change heading holds an id"
        }
      ],
      else: []
  end

  defp collision_findings(tree) do
    tree
    |> collisions()
    |> Enum.map_reduce(%{}, fn collision, next ->
      {hint, next} = next_free(tree, collision, next)
      {%Finding{rule: "requirement ids", message: describe(collision) <> hint}, next}
    end)
    |> elem(0)
  end

  defp next_free(tree, {id, shape, _}, next) when shape in [:two_changes, :also_in_spec] do
    case String.split(id, "/FR-") do
      [namespace, _] ->
        n = Map.get_lazy(next, namespace, fn -> highest(tree, namespace) + 1 end)
        free = "#{namespace}/FR-#{String.pad_leading("#{n}", 3, "0")}"
        {"; next free: #{free}", Map.put(next, namespace, n + 1)}

      _ ->
        {"", next}
    end
  end

  defp next_free(_tree, _collision, next), do: {"", next}

  defp highest(tree, namespace) do
    bodies =
      Enum.map(tree.specs ++ tree.archived_deltas, &elem(&1, 2)) ++
        Enum.map(deltas(tree), &elem(&1, 2))

    bodies
    |> Enum.flat_map(&all_titles/1)
    |> Enum.flat_map(&ids/1)
    |> Enum.flat_map(fn id ->
      with [^namespace, number] <- String.split(id, "/FR-"),
           {n, _} <- Integer.parse(number),
           do: [n],
           else: (_ -> [])
    end)
    |> Enum.max(fn -> 0 end)
  end

  @doc """
  Every collision in `tree`, sorted. Each entry is
  `{id, :two_changes, changes}`, `{id, :also_in_spec, [change]}`,
  `{id, :misfiled, [change]}`, `{id, :duplicate_heading, [path]}` or
  `{id, :duplicate_across, paths}`.

  When the spec holds the id, the change renumbers; when only in-flight
  changes contest it, the earliest `created:` keeps it. The finding for an
  ADDED collision names the next free id of its namespace, counting every
  heading in the specs, the open changes and the archive, as
  `mix gatehouse.openspec.id_next` does. A tree with no id at all is an
  advisory finding, read 0 requirements (`verification/FR-1001`).
  """
  def collisions(%Tree{} = tree) do
    held = held_ids(tree)
    replaced = replaced_ids(tree)

    claimed =
      Enum.flat_map(claimed_ids(tree), fn {id, claimants} ->
        cond do
          length(claimants) > 1 ->
            [{id, :two_changes, Enum.sort(claimants)}]

          Map.has_key?(held, id) and {id, hd(claimants)} not in replaced ->
            [{id, :also_in_spec, claimants}]

          true ->
            []
        end
      end)

    across = duplicate_across(tree)
    across_ids = MapSet.new(across, &elem(&1, 0))
    headings = Enum.reject(duplicate_headings(tree), &MapSet.member?(across_ids, elem(&1, 0)))

    Enum.sort(claimed ++ misfiled(tree, held) ++ across ++ headings)
  end

  defp duplicate_headings(tree) do
    Enum.flat_map(tree.specs, fn {_capability, path, body} ->
      body
      |> all_titles()
      |> Enum.flat_map(&(&1 |> ids() |> Enum.uniq()))
      |> Enum.frequencies()
      |> Enum.filter(fn {_id, count} -> count > 1 end)
      |> Enum.map(fn {id, _} -> {id, :duplicate_heading, [path]} end)
    end)
  end

  defp duplicate_across(tree) do
    tree.specs
    |> Enum.flat_map(fn {_capability, path, body} ->
      body |> all_titles() |> Enum.flat_map(&ids/1) |> Enum.uniq() |> Enum.map(&{&1, path})
    end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.filter(fn {_id, paths} -> length(paths) > 1 end)
    |> Enum.map(fn {id, paths} -> {id, :duplicate_across, Enum.sort(paths)} end)
  end

  defp deltas(tree) do
    for change <- tree.changes, {capability, _path, body} <- change.deltas do
      {change.id, capability, body}
    end
  end

  defp misfiled(tree, held) do
    tree
    |> deltas()
    |> Enum.flat_map(fn {change, capability, body} ->
      body
      |> titles_under(["MODIFIED", "REMOVED"])
      |> Enum.flat_map(&ids/1)
      |> Enum.filter(&(Map.has_key?(held, &1) and capability not in held[&1]))
      |> Enum.map(&{&1, :misfiled, [change]})
    end)
    |> Enum.uniq()
  end

  defp replaced_ids(tree) do
    tree
    |> deltas()
    |> Enum.flat_map(fn {change, _capability, body} ->
      body |> titles_under(["REMOVED"]) |> Enum.flat_map(&ids/1) |> Enum.map(&{&1, change})
    end)
    |> MapSet.new()
  end

  defp claimed_ids(tree) do
    tree
    |> deltas()
    |> Enum.reduce(%{}, fn {change, _capability, body}, acc ->
      body
      |> titles_under(["ADDED"])
      |> Enum.flat_map(&ids/1)
      |> Enum.reduce(acc, fn id, acc ->
        Map.update(acc, id, [change], &Enum.uniq([change | &1]))
      end)
    end)
  end

  defp held_ids(tree) do
    tree.specs
    |> Enum.flat_map(fn {capability, _path, body} ->
      body |> all_titles() |> Enum.flat_map(&ids/1) |> Enum.map(&{&1, capability})
    end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
  end

  @doc false
  @spec modified_ids(String.t()) :: [String.t()]
  def modified_ids(body),
    do: body |> titles_under(["MODIFIED", "REMOVED"]) |> Enum.flat_map(&ids/1)

  @doc false
  # The ids of the requirement headings a delta adds or modifies (`verification/FR-1293`).
  @spec anchor_ids(String.t()) :: [String.t()]
  def anchor_ids(body),
    do: body |> titles_under(["ADDED", "MODIFIED"]) |> Enum.flat_map(&ids/1)

  @doc false
  # The ids of every requirement heading in `text`, in order.
  @spec heading_ids(String.t()) :: [String.t()]
  def heading_ids(text), do: text |> all_titles() |> Enum.flat_map(&ids/1)

  @doc false
  # The ids of every scenario anchor `{#ID/SN}` in `text`, in order.
  @spec scenario_ids(String.t()) :: [String.t()]
  def scenario_ids(text),
    do: for([_, id] <- Regex.scan(@scenario, text), do: id)

  defp titles_under(content, verbs) do
    content
    |> String.split("\n")
    |> Enum.reduce({[], nil}, fn line, {acc, verb} ->
      cond do
        section = Regex.named_captures(@section, line) -> {acc, section["verb"]}
        verb not in verbs -> {acc, verb}
        req = Regex.named_captures(@requirement, line) -> {[req["title"] | acc], verb}
        true -> {acc, verb}
      end
    end)
    |> elem(0)
  end

  defp all_titles(content) do
    content
    |> String.split("\n")
    |> Enum.flat_map(fn line ->
      case Regex.named_captures(@requirement, line) do
        nil -> []
        %{"title" => title} -> [title]
      end
    end)
  end

  defp ids(title) do
    quoted = Regex.scan(@id, title) |> Enum.map(fn [_, id] -> id end)
    if id = leading_id(title), do: Enum.uniq([id | quoted]), else: quoted
  end

  @doc false
  @spec leading_id(String.t()) :: String.t() | nil
  def leading_id(title) do
    case Regex.run(@leading, title, capture: :all_names) do
      [id] -> id
      nil -> nil
    end
  end

  @doc "One collision as a line."
  def describe({id, :two_changes, changes}), do: "#{id}  claimed by #{Enum.join(changes, ", ")}"

  def describe({id, :also_in_spec, [change]}),
    do: "#{id}  ADDED by #{change}, already held by the spec"

  def describe({id, :misfiled, [change]}),
    do: "#{id}  modified by #{change} under a spec that does not hold it"

  def describe({id, :duplicate_heading, [path]}),
    do: "#{id}  on more than one requirement heading in #{path}"

  def describe({id, :duplicate_across, paths}),
    do: "#{id}  on requirement headings in #{Enum.join(paths, ", ")}"
end
