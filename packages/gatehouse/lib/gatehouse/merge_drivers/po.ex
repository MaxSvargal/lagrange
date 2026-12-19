defmodule Gatehouse.MergeDrivers.Po do
  @moduledoc """
  The `po` merge driver of a gettext catalog (`coding-loop/FR-2690`). Entries
  are keyed by `msgctxt` and `msgid`: an entry one side added, changed or
  removed takes that side, an entry both sides changed alike is kept once,
  an entry whose sides differ in comments alone (a moved `#:` reference) or in the
  header keeps ours, and an entry whose msgid or msgstr lines both sides changed
  differently stays marked. The output is
  sorted by `msgid` as `mix gettext.extract --sort-by-msgid` writes it, the
  header first. A side that does not parse takes git's text merge.
  Uses Elixir's standard library alone, so `priv/po_merge.exs` loads it from
  source in a checkout with no build.
  """
  @moduledoc tier: :internal

  @doc """
  The merge of three catalog texts: `{:ok, text}`, or `{:conflict, text}`
  with each entry it could not resolve left marked.
  """
  @spec merge(String.t(), String.t(), String.t(), pos_integer()) ::
          {:ok, String.t()} | {:conflict, String.t()}
  def merge(base, ours, theirs, marker \\ 7) do
    with {:ok, b} <- entries(base), {:ok, o} <- entries(ours), {:ok, t} <- entries(theirs) do
      keys = Enum.uniq(Map.keys(b) ++ Map.keys(o) ++ Map.keys(t))

      picked =
        for key <- Enum.sort_by(keys, fn {ctxt, id} -> {id, ctxt || ""} end),
            do: pick(key, b[key], o[key], t[key], marker)

      text = picked |> Enum.map(&elem(&1, 1)) |> Enum.reject(&is_nil/1) |> Enum.join("\n\n")
      status = if Enum.any?(picked, &match?({:conflict, _}, &1)), do: :conflict, else: :ok
      {status, text <> "\n"}
    else
      :error -> text_merge(base, ours, theirs, marker)
    end
  end

  @doc "Runs the driver on git's `%O %A %B %P %L`, writes the merge over `%A` and returns its exit status."
  @spec main([String.t()]) :: 0 | 1
  def main([base, ours, theirs, _path | rest]) do
    marker = with [size | _] <- rest, {n, ""} <- Integer.parse(size), do: n, else: (_ -> 7)
    {status, text} = merge(File.read!(base), File.read!(ours), File.read!(theirs), marker)
    File.write!(ours, text)
    if status == :ok, do: 0, else: 1
  end

  defp pick(_key, _base, same, same, _marker), do: {:ok, same}
  defp pick(_key, base, base, theirs, _marker), do: {:ok, theirs}
  defp pick(_key, base, ours, base, _marker), do: {:ok, ours}
  defp pick({nil, ""}, _base, ours, _theirs, _marker), do: {:ok, ours}

  defp pick(_key, base, ours, theirs, marker) do
    case {body(base), body(ours), body(theirs)} do
      {_, same, same} -> {:ok, ours}
      {base, base, _} -> {:ok, theirs}
      {base, _, base} -> {:ok, ours}
      _ -> conflict(ours, theirs, marker)
    end
  end

  defp body(nil), do: nil

  defp body(block),
    do:
      block
      |> String.split("\n")
      |> Enum.reject(&(String.starts_with?(&1, "#") and not String.starts_with?(&1, "#~")))

  defp conflict(ours, theirs, marker) do
    marked =
      [String.duplicate("<", marker) <> " ours", ours, String.duplicate("=", marker), theirs] ++
        [String.duplicate(">", marker) <> " theirs"]

    {:conflict, marked |> Enum.reject(&is_nil/1) |> Enum.join("\n")}
  end

  defp text_merge(base, ours, theirs, marker) do
    dir = Path.join(System.tmp_dir!(), "po-merge-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)

    try do
      files =
        for {name, text} <- [ours: ours, base: base, theirs: theirs] do
          path = Path.join(dir, Atom.to_string(name))
          File.write!(path, text)
          path
        end

      labels = ["-L", "ours", "-L", "base", "-L", "theirs"]
      args = ["merge-file", "-p", "--marker-size=#{marker}" | labels] ++ files

      case System.cmd("git", args) do
        {text, 0} -> {:ok, text}
        {text, _} -> {:conflict, text}
      end
    after
      File.rm_rf(dir)
    end
  end

  @doc """
  The entries of a catalog text keyed by `{msgctxt, msgid}`, each the text of
  its block, or `:error` when a block names no `msgid` or a key twice.
  """
  @spec entries(String.t()) :: {:ok, %{{String.t() | nil, String.t()} => String.t()}} | :error
  def entries(text) do
    text
    |> String.split(~r/\n[ \t]*\n/, trim: true)
    |> Enum.map(&String.trim_trailing/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.reduce_while({:ok, %{}}, fn block, {:ok, acc} ->
      case key(block) do
        nil -> {:halt, :error}
        key when is_map_key(acc, key) -> {:halt, :error}
        key -> {:cont, {:ok, Map.put(acc, key, block)}}
      end
    end)
  end

  defp key(block) do
    lines = String.split(block, "\n")

    with id when id != nil <- field(lines, "msgid"),
         do: {field(lines, "msgctxt"), id}
  end

  defp field(lines, name) do
    lines
    |> Enum.map(&String.replace_prefix(&1, "#~ ", ""))
    |> Enum.drop_while(&(not String.starts_with?(&1, name <> " ")))
    |> case do
      [] ->
        nil

      [first | rest] ->
        more = Enum.take_while(rest, &String.starts_with?(&1, "\""))
        Enum.map_join([String.replace_prefix(first, name <> " ", "") | more], &unquote_line/1)
    end
  end

  defp unquote_line(line), do: line |> String.trim() |> String.trim("\"")
end
