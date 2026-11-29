defmodule Lagrange.Loop.Waste.Session do
  @moduledoc """
  One agent CLI session transcript reduced to its waste figures
  (`coding-loop/FR-1667`): rounds, peak context, price-weighted tokens,
  rounds before the first edit, tool calls and output bytes by command class,
  polls of files the session itself wrote and repeated reads of one file.
  Only counts, command classes and file base names leave it, never a prompt,
  a command line or a tool's output.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Agent.Stream
  alias Lagrange.Loop.Weights

  @edits ~w(Edit Write MultiEdit NotebookEdit)
  @two ~w(mix git ssh npm npx openspec docker systemctl elixir bash sh)
  @wrappers ~w(nice env timeout time command exec nohup sudo)
  @valued ~w(-n -u -g -k -s)
  @word ~r/^[A-Za-z0-9_.:@+-]{1,40}$/
  @wait ~r/\b(sleep|until|while)\b/
  @readers ~w(cat tail head grep wc less ls stat test [ jq sed awk)

  @doc "The figures of the transcript `lines` (decoded JSON objects), string keyed."
  @spec figures([map()], Weights.t()) :: map()
  def figures(lines, weights \\ Weights.defaults()) do
    calls = Stream.calls(lines)
    uses = uses(lines)
    sizes = sizes(lines)
    reads = reads(uses)
    branch = Enum.find_value(lines, &string(&1["gitBranch"]))
    times = for l <- lines, t = string(l["timestamp"]), do: t

    counts =
      Map.new([:input, :cache_creation, :cache_read, :output], fn key ->
        {key, calls |> Enum.map(&Map.fetch!(&1, key)) |> Enum.sum()}
      end)

    %{
      "session" => Enum.find_value(lines, &string(&1["sessionId"])),
      "branch" => branch,
      "change" => change(branch),
      "started_at" => List.first(times),
      "ended_at" => List.last(times),
      "rounds" => length(calls),
      "peak" => calls |> Enum.map(& &1.context) |> Enum.max(fn -> 0 end),
      "weighted" => Weights.weigh(counts, weights),
      "before_first_edit" =>
        Enum.find_index(calls, fn c -> Enum.any?(c.tools, &(&1 in @edits)) end) ||
          length(calls),
      "tool_calls" => length(uses),
      "output_bytes" => sizes |> Map.values() |> Enum.sum(),
      "classes" => classes(uses, sizes),
      "polls" => polls(uses),
      "repeated_reads" => reads |> Map.values() |> Enum.map(&(&1 - 1)) |> Enum.sum(),
      "top_read" => top_read(reads)
    }
  end

  @doc """
  The class of one tool call: the tool's name, or for `Bash` the command's
  first word (and its second for `mix`, `git` and the like) past `cd`, variable
  assignments and wrappers such as `nice` and `timeout`; `wait-loop` for a
  `sleep`, `until` or `while`, `other` for a word that is not a plain name.
  """
  @spec class(String.t(), map()) :: String.t()
  def class("Bash", input), do: command_class(string(input["command"]) || "")
  def class(name, _input), do: name

  defp command_class(command) do
    if Regex.match?(@wait, command) do
      "wait-loop"
    else
      command
      |> String.split(~r/&&|;|\|\||\(|\)|\n/)
      |> Enum.map(&(&1 |> String.split() |> unwrap()))
      |> Enum.reject(&(&1 == [] or match?(["cd" | _], &1) or match?(["export" | _], &1)))
      |> List.first([])
      |> words()
    end
  end

  defp unwrap([word | rest]) do
    cond do
      String.contains?(word, "=") and not String.starts_with?(word, "-") -> unwrap(rest)
      word in @wrappers -> rest |> drop_options() |> unwrap()
      true -> [word | rest]
    end
  end

  defp unwrap([]), do: []

  # The options of a wrapper and their values: `-n 19`, `-u NAME`, `600`, `A=B`.
  defp drop_options([opt, value | rest]) when opt in @valued do
    if String.starts_with?(value, "-"), do: drop_options([value | rest]), else: drop_options(rest)
  end

  defp drop_options([word | rest]) do
    if String.starts_with?(word, "-") or Regex.match?(~r/^[0-9]+[smh]?$/, word) or
         String.contains?(word, "="),
       do: drop_options(rest),
       else: [word | rest]
  end

  defp drop_options([]), do: []

  defp words([]), do: "other"

  defp words([first | rest]) do
    first = Path.basename(first)

    cond do
      not Regex.match?(@word, first) -> "other"
      first in @two -> first <> second(first, rest)
      true -> first
    end
  end

  defp second("git", ["-C", _ | rest]), do: second("git", rest)

  defp second("ssh", rest),
    do:
      rest |> Enum.reject(&String.starts_with?(&1, "-")) |> Enum.drop(1) |> then(&second(nil, &1))

  defp second(_first, ["-" <> _ | rest]), do: second(nil, rest)

  defp second(_first, [word | _]) do
    if Regex.match?(@word, word), do: " " <> word, else: ""
  end

  defp second(_first, []), do: ""

  # Each tool call in order: `{id, name, input}`.
  defp uses(lines) do
    for %{"type" => "assistant", "message" => %{"content" => content}} <- lines,
        is_list(content),
        %{"type" => "tool_use", "id" => id, "name" => name} = use <- content,
        uniq: true,
        do: {id, name, if(is_map(use["input"]), do: use["input"], else: %{})}
  end

  # The output bytes of each tool call's result, by the call's id.
  defp sizes(lines) do
    for %{"type" => "user", "message" => %{"content" => content}} <- lines,
        is_list(content),
        %{"type" => "tool_result", "tool_use_id" => id} = result <- content,
        into: %{},
        do: {id, size(result["content"])}
  end

  defp size(text) when is_binary(text), do: byte_size(text)
  defp size(list) when is_list(list), do: list |> Enum.map(&size/1) |> Enum.sum()
  defp size(%{"text" => text}) when is_binary(text), do: byte_size(text)
  defp size(%{} = map), do: map |> JSON.encode!() |> byte_size()
  defp size(_other), do: 0

  defp classes(uses, sizes) do
    Enum.reduce(uses, %{}, fn {id, name, input}, acc ->
      Map.update(
        acc,
        class(name, input),
        %{"calls" => 1, "bytes" => Map.get(sizes, id, 0)},
        &%{"calls" => &1["calls"] + 1, "bytes" => &1["bytes"] + Map.get(sizes, id, 0)}
      )
    end)
  end

  # A read of a file an earlier command of the session wrote by `>`, `>>` or `tee`.
  defp polls(uses) do
    {_, n} =
      Enum.reduce(uses, {MapSet.new(), 0}, fn {_id, name, input}, {written, n} ->
        targets = written(name, input)
        n = if polled?(name, input, written, targets), do: n + 1, else: n
        {MapSet.union(written, targets), n}
      end)

    n
  end

  defp written("Bash", input) do
    command = string(input["command"]) || ""

    for [_, path] <- Regex.scan(~r/(?:\d?>>?|\btee(?:\s+-a)?)\s*([^\s;&|<>()]+)/, command),
        not String.starts_with?(path, "&"),
        path != "/dev/null",
        into: MapSet.new(),
        do: path
  end

  defp written(_name, _input), do: MapSet.new()

  defp polled?("Bash", input, written, targets) do
    words = String.split(string(input["command"]) || "", ~r/[\s;&|<>()'"]+/, trim: true)

    Enum.any?(words, &(&1 in @readers)) and
      Enum.any?(words, &(MapSet.member?(written, &1) and not MapSet.member?(targets, &1)))
  end

  defp polled?(name, input, written, _targets) when name in ["Read", "Grep"] do
    path = string(input["file_path"]) || string(input["path"])
    path != nil and Enum.any?(written, &(&1 == path or String.ends_with?(path, "/" <> &1)))
  end

  defp polled?(_name, _input, _written, _targets), do: false

  defp reads(uses) do
    uses
    |> Enum.flat_map(fn
      {_, "Read", %{"file_path" => path}} when is_binary(path) -> [path]
      _ -> []
    end)
    |> Enum.frequencies()
  end

  defp top_read(reads) when map_size(reads) == 0, do: nil

  defp top_read(reads) do
    {path, n} = Enum.max_by(reads, fn {path, n} -> {n, path} end)
    %{"file" => Path.basename(path), "reads" => n}
  end

  defp change("loop/" <> rest), do: rest |> String.split("/") |> List.first()
  defp change(_branch), do: nil

  defp string(s) when is_binary(s) and s != "", do: s
  defp string(_other), do: nil
end
