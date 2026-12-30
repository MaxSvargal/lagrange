defmodule Gatehouse.OpenSpec.Scr do
  @moduledoc """
  What an SCR file says about the tasks it covers (`verification/FR-1135`).
  An SCR is accepted when it holds `Decision: accepted ...`, `Status:
  accepted` or `Status: applied`; `Status: decided` alone, or a rejected,
  withdrawn or superseded SCR, is not. Its `Covers:` lines name anchors,
  `<tasks path>#<task number>` for a task.

  `Gatehouse.OpenSpec.PersonQueue` keeps its wider rule: there an SCR
  leaves the queue once decided either way.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Base

  @accepted ~r/^(Decision:\s*accepted\b|Status:\s*(accepted|applied)\b)/im
  @covers ~r/^Covers:\s*(\S+)/m

  @doc "Whether the SCR text is accepted."
  @spec accepted?(String.t()) :: boolean()
  def accepted?(text), do: Regex.match?(@accepted, text)

  @doc "The anchors the SCR text's `Covers:` lines name."
  @spec covers(String.t()) :: [String.t()]
  def covers(text), do: for([_, anchor] <- Regex.scan(@covers, text), do: anchor)

  @radius ~r/^##[^\n]*\n\s*([^\n]+)/m

  @doc """
  The blast radius an SCR text states: the one word of `contained`, `coupled`
  and `critical` on the first line under any `##` heading; `nil` when it
  states none, or the template's three.
  """
  @spec radius(String.t()) :: String.t() | nil
  def radius(text) do
    lines =
      for [_, line] <- Regex.scan(@radius, text),
          do:
            Regex.run(
              ~r/^[`*_]*(contained|coupled|critical)\b(?!.*\b(?:contained|coupled|critical)\b)/i,
              line
            )

    case lines
         |> Enum.reject(&is_nil/1)
         |> Enum.map(&String.downcase(List.last(&1)))
         |> Enum.uniq() do
      [radius] -> radius
      _ -> nil
    end
  end

  @doc """
  The anchors that accepted SCRs under `changes` (relative to `root`)
  cover. For `:agent` each SCR is read as `base` holds it, so an acceptance
  the agent's own diff adds does not count; for anyone else, as the
  working tree holds it.
  """
  @spec sanctioned(Path.t(), String.t(), Path.t(), Gatehouse.Actor.t()) :: MapSet.t(String.t())
  def sanctioned(root, base, changes, actor) do
    for abs <- Path.wildcard(Path.join([root, changes, "*", "scr", "*.md"])),
        {:ok, text} <- [read(root, base, Path.relative_to(abs, root), actor)],
        accepted?(text),
        anchor <- covers(text),
        into: MapSet.new(),
        do: anchor
  end

  @status ~r/^Status:[ \t]*(\S+)/im
  @tasks_line ~r/^Tasks:(.*)$/m
  @item ~r/^(\d+)\.(\d+)(?:-(\d+)\.(\d+))?$/

  @doc """
  Whether an SCR text is open (`verification/FR-9148`): not accepted or
  applied (`accepted?/1`), and without `Status:` `rejected`, `withdrawn` or
  `superseded`, a product's own word read through `statuses`
  (`openspec: [scr_statuses:]`). An SCR with no `Status:` line is open.
  """
  @spec open?(String.t(), map()) :: boolean()
  def open?(text, statuses \\ %{}) do
    word =
      case Regex.run(@status, text) do
        [_, value] -> Map.get(statuses, value, value)
        nil -> nil
      end

    not accepted?(text) and word not in ~w(accepted applied rejected withdrawn superseded)
  end

  @doc """
  The ids among `ids` (the change's task ids) that an SCR text names
  (`verification/FR-9148`): a `Covers: tasks.md#N` line, or an item of a
  line starting `Tasks:` or a header in `headers`. Items are comma-separated
  ids or ranges `A.B-C.D`; a range holds every id from `A.B` to `C.D`
  inclusive in `(group, number)` order, across groups.
  """
  @spec tasks(String.t(), [String.t()], [String.t()]) :: [String.t()]
  def tasks(text, headers, ids) do
    covered =
      for anchor <- covers(text),
          [_, id] <- [Regex.run(~r/#(\d+\.\d+)$/, anchor)],
          id in ids,
          do: id

    listed =
      for line <- header_lines(text, headers),
          item <- String.split(line, [",", ";"]),
          item = item |> String.trim() |> String.trim("`") |> String.trim_trailing("."),
          id <- expand(item, ids),
          do: id

    Enum.uniq(covered ++ listed)
  end

  defp header_lines(text, headers) do
    own = for [_, rest] <- Regex.scan(@tasks_line, text), do: rest

    extra =
      for header <- headers,
          [_, rest] <- Regex.scan(~r/^#{Regex.escape(header)}[ \t]*:?(.*)$/m, text),
          do: rest

    own ++ extra
  end

  defp expand(item, ids) do
    case Regex.run(@item, item) do
      [_, g, n] ->
        if "#{g}.#{n}" in ids, do: ["#{g}.#{n}"], else: []

      [_, g1, n1, g2, n2] ->
        {lo, hi} = {key(g1, n1), key(g2, n2)}
        Enum.filter(ids, fn id -> (k = id_key(id)) && k >= lo && k <= hi end)

      _ ->
        []
    end
  end

  defp key(g, n), do: {String.to_integer(g), String.to_integer(n)}

  defp id_key(id) do
    case Regex.run(~r/^(\d+)\.(\d+)$/, id) do
      [_, g, n] -> key(g, n)
      nil -> nil
    end
  end

  defp read(root, base, rel, :agent), do: Base.show(root, base, rel)
  defp read(root, _base, rel, _actor), do: File.read(Path.join(root, rel))
end
