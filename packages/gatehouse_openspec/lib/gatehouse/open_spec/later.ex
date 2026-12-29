defmodule Gatehouse.OpenSpec.Later do
  @moduledoc """
  Where a task deferred by `{later: TARGET}` goes (`verification/FR-10632`):
  TARGET, the marker's first word, names an open change or a file of the
  repository. When every open task of a change is deferred, its archive
  first appends each one to its target, with the person files it names, and
  ticks its line naming the target (`verification/FR-10633`).
  """
  @moduledoc tier: :public

  alias Gatehouse.OpenSpec.{PersonFiles, Tasks, Tree}

  @later ~r/\s*\{later:[^}]*\}/
  @person ~r/person\/[\w.-]*\w/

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

      copied =
        moves
        |> Enum.group_by(&elem(&1, 1))
        |> Enum.flat_map(fn {to, ts} -> append(root, changes, to, change, lines, ts) end)

      File.write!(path, tick(lines, moves))
      saved ++ copied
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

    names =
      names(root, changes, to, change, Enum.map(ts, fn {t, _} -> {t, block(lines, t.line)} end))

    renamed = &Regex.replace(@person, &1, fn name -> elem(Map.get(names, name, {name}), 0) end)

    items =
      ts
      |> Enum.with_index(1)
      |> Enum.map_join("\n", fn {{t, _}, i} ->
        [first | rest] = block(lines, t.line)
        text = String.trim(Regex.replace(@later, Tasks.line(first).text, ""))

        ["- [ ] #{number.(i)}#{text} (from #{change} #{t.id})" | strip(rest)]
        |> Enum.join("\n")
        |> renamed.()
      end)

    File.write!(path, String.trim_trailing(body) <> "\n\n#{head}\n\n#{items}\n")

    for {from, {name, id}} <- names,
        do: copy(root, Path.join(changes, change), from, Path.join(Path.dirname(path), name), id)
  end

  # Each person file of `change` the moved `blocks` name, with its next free name in the
  # target change and the first task that names it. A file target holds no person files.
  defp names(_root, _changes, {:doc, _}, _change, _blocks), do: %{}

  defp names(root, changes, {:change, id}, change, blocks) do
    held = PersonFiles.files(root, Path.join(changes, change))

    last =
      for path <- PersonFiles.files(root, Path.join(changes, id)),
          {n, _} <- [path |> Path.basename() |> Integer.parse()],
          reduce: 0,
          do: (last -> max(last, n))

    named =
      for {t, block} <- blocks,
          [name] <- Regex.scan(@person, Enum.join(block, "\n")),
          Path.join([changes, change, name]) in held,
          do: {name, t.id}

    named
    |> Enum.uniq_by(&elem(&1, 0))
    |> Enum.with_index(last + 1)
    |> Map.new(fn {{name, task}, n} ->
      rest = name |> Path.basename() |> String.replace(~r/^\d+-/, "")
      {name, {"person/#{n |> to_string() |> String.pad_leading(3, "0")}-#{rest}", task}}
    end)
  end

  defp copy(root, dir, from, path, task) do
    text = File.read!(Path.join([root, dir, from]))

    note =
      if PersonFiles.kind(from) == :action,
        do:
          "\nMoved here from task #{task} of `#{Path.basename(dir)}`, the change this text speaks of.\n",
        else: ""

    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text <> note)
    {path, nil}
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
