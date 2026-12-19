defmodule Gatehouse.OpenSpec.Later do
  @moduledoc """
  Where a task deferred by `{later: TARGET}` goes (`verification/FR-10632`):
  TARGET, the marker's first word, names an open change or a file of the
  repository. When every open task of a change is deferred, its archive
  first appends each one to its target and ticks its line naming the target
  (`verification/FR-10633`).
  """
  @moduledoc tier: :public

  alias Gatehouse.OpenSpec.{Tasks, Tree}

  @later ~r/\s*\{later:[^}]*\}/

  @doc "The target `value` of a `{later:}` marker names under `root`, or `nil`."
  @spec target(String.t() | nil, Path.t(), String.t()) ::
          {:change, String.t()} | {:doc, String.t()} | nil
  def target(value, root, changes) do
    word = value |> to_string() |> String.split() |> List.first("") |> String.trim("`")

    cond do
      word == "" or Path.type(word) != :relative or ".." in Path.split(word) ->
        nil

      word =~ ~r/^[a-z0-9][a-z0-9-]*$/ and word != "archive" and
          File.regular?(Path.join([root, changes, word, ".openspec.yaml"])) ->
        {:change, word}

      File.regular?(Path.join(root, word)) ->
        {:doc, word}

      true ->
        nil
    end
  end

  @doc """
  Moves the deferred tasks of `change` under `root` to their targets when
  every open task is deferred. The files it wrote, each with its earlier
  body (`nil` when it made the file), for `restore/1`.
  """
  @spec move(Path.t(), String.t()) :: [{Path.t(), String.t() | nil}]
  def move(root, change) do
    changes = Tree.changes_dir(Gatehouse.OpenSpec.settings(root)[:root])
    path = Path.join([root, changes, change, "tasks.md"])
    body = if File.regular?(path), do: File.read!(path), else: ""
    open = Enum.reject(Tasks.parse(body), &(&1.box == :ticked))

    moves =
      for t <- open,
          Enum.all?(open, &Tasks.deferred?/1),
          to = target(t.markers["later"], root, changes),
          to != {:change, change},
          do: {t, to}

    if moves == [] do
      []
    else
      lines = String.split(body, "\n")

      saved = [
        {path, body}
        | Enum.map(Enum.uniq(Enum.map(moves, &elem(&1, 1))), &save(root, changes, &1))
      ]

      moves
      |> Enum.group_by(&elem(&1, 1))
      |> Enum.each(fn {to, ts} -> append(root, changes, to, change, lines, ts) end)

      File.write!(path, tick(lines, moves))
      saved
    end
  end

  @doc "Puts back the files `move/2` wrote."
  @spec restore([{Path.t(), String.t() | nil}]) :: :ok
  def restore(saved) do
    Enum.each(saved, fn
      {path, nil} -> File.rm(path)
      {path, body} -> File.write!(path, body)
    end)
  end

  defp file(root, changes, {:change, id}), do: Path.join([root, changes, id, "tasks.md"])
  defp file(root, _changes, {:doc, doc}), do: Path.join(root, doc)

  defp save(root, changes, to) do
    path = file(root, changes, to)
    {path, if(File.regular?(path), do: File.read!(path))}
  end

  defp append(root, changes, to, change, lines, ts) do
    path = file(root, changes, to)
    body = if File.regular?(path), do: File.read!(path), else: ""

    {head, number} =
      case to do
        {:change, _} ->
          n =
            1 +
              Enum.max([
                0
                | for(%{id: "" <> id} <- Tasks.parse(body), do: id |> Integer.parse() |> elem(0))
              ])

          {"## #{n}. Moved from #{change}", &"#{n}.#{&1} "}

        {:doc, _} ->
          {"## Moved from #{change}", fn _ -> "" end}
      end

    items =
      ts
      |> Enum.with_index(1)
      |> Enum.map_join("\n", fn {{t, _}, i} ->
        [first | rest] = block(lines, t.line)
        text = String.trim(Regex.replace(@later, Tasks.line(first).text, ""))
        Enum.join(["- [ ] #{number.(i)}#{text} (from #{change} #{t.id})" | strip(rest)], "\n")
      end)

    File.write!(path, String.trim_trailing(body) <> "\n\n#{head}\n\n#{items}\n")
  end

  defp block(lines, first) do
    [
      Enum.at(lines, first - 1)
      | lines
        |> Enum.drop(first)
        |> Enum.take_while(&(Tasks.line(&1) == nil and &1 =~ ~r/^\s+\S/))
    ]
  end

  defp tick(lines, moves) do
    at = Map.new(moves, fn {t, to} -> {t.line, to} end)

    under =
      MapSet.new(
        for {t, _} <- moves, n <- t.line..(t.line + length(block(lines, t.line)) - 1)//1, do: n
      )

    lines
    |> Enum.with_index(1)
    |> Enum.flat_map(fn {line, n} ->
      case at do
        %{^n => {_, name}} ->
          [
            Regex.replace(~r/^(\s*- )\[[ ~]\]/, Regex.replace(@later, line, ""), "\\1[x]") <>
              " {no-behavior: moved to #{name}}"
          ]

        _ ->
          if MapSet.member?(under, n), do: strip([line]), else: [line]
      end
    end)
    |> Enum.join("\n")
  end

  defp strip(lines) do
    for line <- lines, line = Regex.replace(@later, line, ""), String.trim(line) != "", do: line
  end
end
