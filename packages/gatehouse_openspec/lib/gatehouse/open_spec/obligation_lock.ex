defmodule Gatehouse.OpenSpec.ObligationLock do
  @moduledoc """
  The `lock:` file holds one row per living requirement: a digest of its
  normative sentences, then one row per scenario with a digest of its
  clauses (`verification/FR-072`). Text outside normative sentences, and
  `ash-derived` regions, never reach a row, so rationale moves freely and
  an obligation changes only with its row. With no `lock:` setting the
  check finds nothing.

  A requirement is keyed by its backticked id, else its `{#...}` anchor,
  else `<capability>: <title>`; a scenario by its anchor, else its title.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding

  @requirement ~r/^###\s+Requirement:\s+(?<title>.+?)\s*$/
  @scenario ~r/^####\s+Scenario:\s+(?<title>.+?)\s*$/
  @heading ~r/^\#{1,3}\s/
  @backticked ~r/`([A-Za-z0-9-]+\/FR-[0-9a-z]+|[0-9]{3}-FR-[0-9a-z]+)`/
  @anchor ~r/\{#([^}\s]+)\}/
  @region_start ~r/^\s*<!-- ash-derived:start/
  @region_end ~r/^\s*<!-- ash-derived:end/
  @normative ~r/\b(?:MUST|SHALL|SHOULD|REQUIRED)\b/
  @item ~r/^\s*(?:[-*+]|\d+\.)\s/

  @type row :: {String.t(), String.t(), [{String.t(), String.t()}]}

  @impl true
  def findings(root) do
    case Gatehouse.OpenSpec.settings(root)[:lock] do
      nil ->
        []

      file ->
        locked = root |> Path.join(file) |> File.read!() |> parse_lock()
        root |> rows() |> compare(locked, file)
    end
  end

  @doc "The rows of every living spec under `root`, sorted by key."
  @spec rows(Path.t()) :: [row()]
  def rows(root) do
    dir = Gatehouse.OpenSpec.settings(root)[:root]

    [root, dir, "specs/*/spec.md"]
    |> Path.join()
    |> Path.wildcard()
    |> Enum.flat_map(&spec_rows(&1 |> Path.dirname() |> Path.basename(), File.read!(&1)))
    |> Enum.sort()
  end

  @doc "The rows of one spec's `body`, in document order."
  @spec spec_rows(String.t(), String.t()) :: [row()]
  def spec_rows(capability, body) do
    body
    |> String.split("\n")
    |> outside_regions()
    |> Enum.chunk_while(nil, &chunk_requirement/2, &flush/1)
    |> Enum.map(fn {title, lines} -> row(capability, title, lines) end)
  end

  defp outside_regions(lines) do
    lines
    |> Enum.reduce({[], false}, fn line, {acc, inside} ->
      cond do
        Regex.match?(@region_start, line) -> {acc, true}
        Regex.match?(@region_end, line) -> {acc, false}
        inside -> {acc, true}
        true -> {[line | acc], false}
      end
    end)
    |> elem(0)
    |> Enum.reverse()
  end

  defp chunk_requirement(line, current) do
    cond do
      match = Regex.named_captures(@requirement, line) ->
        emit(current, {match["title"], []})

      Regex.match?(@heading, line) ->
        emit(current, nil)

      current == nil ->
        {:cont, nil}

      true ->
        {title, lines} = current
        {:cont, {title, [line | lines]}}
    end
  end

  defp emit(nil, next), do: {:cont, next}
  defp emit({title, lines}, next), do: {:cont, {title, Enum.reverse(lines)}, next}

  defp flush(nil), do: {:cont, nil}
  defp flush({title, lines}), do: {:cont, {title, Enum.reverse(lines)}, nil}

  defp row(capability, title, lines) do
    {body, scenarios} = Enum.split_while(lines, &(not Regex.match?(@scenario, &1)))

    {key(capability, title), digest(normative(body)),
     scenarios |> Enum.chunk_while(nil, &chunk_scenario/2, &flush/1) |> Enum.map(&scenario/1)}
  end

  defp chunk_scenario(line, current) do
    case Regex.named_captures(@scenario, line) do
      %{"title" => title} ->
        emit(current, {title, []})

      nil ->
        {title, lines} = current
        {:cont, {title, [line | lines]}}
    end
  end

  defp scenario({title, lines}) do
    id =
      case Regex.run(@anchor, title) do
        [_, anchor] -> anchor
        nil -> title
      end

    {id, digest([lines |> Enum.join(" ") |> normalise()])}
  end

  defp key(capability, title) do
    cond do
      match = Regex.run(@backticked, title) -> Enum.at(match, 1)
      match = Regex.run(@anchor, title) -> Enum.at(match, 1)
      true -> "#{capability}: #{title}"
    end
  end

  @doc "The normative sentences of a requirement body's lines, whitespace normalised."
  @spec normative([String.t()]) :: [String.t()]
  def normative(lines) do
    lines
    |> blocks()
    |> Enum.flat_map(&String.split(&1, ~r/(?<=[.!?])\s+/))
    |> Enum.filter(&Regex.match?(@normative, &1))
  end

  defp blocks(lines) do
    lines
    |> Enum.chunk_while(
      [],
      fn line, acc ->
        cond do
          String.trim(line) == "" -> {:cont, Enum.reverse(acc), []}
          Regex.match?(@item, line) and acc != [] -> {:cont, Enum.reverse(acc), [line]}
          true -> {:cont, [line | acc]}
        end
      end,
      fn acc -> {:cont, Enum.reverse(acc), []} end
    )
    |> Enum.map(&(&1 |> Enum.join(" ") |> normalise()))
    |> Enum.reject(&(&1 == ""))
  end

  defp normalise(text), do: text |> String.split() |> Enum.join(" ")

  defp digest(parts) do
    :sha256
    |> :crypto.hash(Enum.join(parts, "\n"))
    |> Base.encode16(case: :lower)
    |> binary_part(0, 12)
  end

  @doc "`rows` as the lock's text: a requirement row, then a tab-led row per scenario."
  @spec render([row()]) :: String.t()
  def render(rows) do
    header =
      "# One row per living requirement, then one per scenario; `mix gatehouse.openspec.lock --write` rewrites it.\n"

    header <>
      Enum.map_join(rows, fn {key, digest, scenarios} ->
        "#{key}\t#{digest}\n" <> Enum.map_join(scenarios, fn {id, d} -> "\t#{id}\t#{d}\n" end)
      end)
  end

  @doc "The rows a lock's `text` holds."
  @spec parse_lock(String.t()) :: [row()]
  def parse_lock(text) do
    text
    |> String.split("\n", trim: true)
    |> Enum.reject(&String.starts_with?(&1, "#"))
    |> Enum.reduce([], fn
      "\t" <> scenario, [{key, digest, scenarios} | rest] ->
        [id, d] = String.split(scenario, "\t")
        [{key, digest, [{id, d} | scenarios]} | rest]

      line, acc ->
        [key, digest] = String.split(line, "\t")
        [{key, digest, []} | acc]
    end)
    |> Enum.map(fn {key, digest, scenarios} -> {key, digest, Enum.reverse(scenarios)} end)
    |> Enum.reverse()
  end

  @doc "The findings of the `actual` rows against the `locked` ones."
  @spec compare([row()], [row()], String.t()) :: [Finding.t()]
  def compare(actual, locked, file) do
    actual = Map.new(actual, fn {key, d, s} -> {key, {d, s}} end)
    locked = Map.new(locked, fn {key, d, s} -> {key, {d, s}} end)

    for key <- Enum.sort(Enum.uniq(Map.keys(actual) ++ Map.keys(locked))),
        message = message(actual[key], locked[key], file),
        do: %Finding{rule: "obligation lock", file: file, message: "#{key}: #{message}"}
  end

  defp message(same, same, _file), do: nil
  defp message(nil, _locked, _file), do: "a row names no living requirement"
  defp message(_actual, nil, _file), do: "a requirement with no row"

  defp message({d, _}, {locked, _}, _file) when d != locked,
    do: "its normative sentences differ from its row"

  defp message({_, scenarios}, {_, locked}, _file) do
    changed = (scenarios -- locked) ++ (locked -- scenarios)
    ids = changed |> Enum.map(&elem(&1, 0)) |> Enum.uniq()

    "its scenarios differ from its rows: #{Enum.join(ids, ", ")}"
  end

  @doc "Rewrites the lock from the living specs."
  @spec write(Path.t()) :: :ok
  def write(root) do
    file = Path.join(root, Gatehouse.OpenSpec.settings(root)[:lock])
    File.write!(file, root |> rows() |> render())
  end
end
