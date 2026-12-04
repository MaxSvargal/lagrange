defmodule Ops.Gates.SourceRules.UnauthorizedCalls do
  @moduledoc """
  The calls in a package's `lib` that turn Ash authorization off, counted from
  the parsed source against `ops/baselines/unauthorized_calls.ceiling`
  (`platform/FR-341`). A package without a row is held at zero; a row equals
  its package's count and never passes the base's.
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules
  import Ops.Gates.SourceRules, only: [lib: 0]

  alias Gatehouse.Bookkeeping.AtBase

  @ceiling "ops/baselines/unauthorized_calls.ceiling"
  @fix "authorize with an actor or a policy"

  @impl true
  def rules, do: [rule("unauthorized_calls", &check/1)]

  defp check(root) do
    rows = rows(root)
    counts = counts(root)
    base = base(root)

    packages = Enum.uniq(Map.keys(counts) ++ Map.keys(rows))
    Enum.flat_map(packages, &package(&1, counts[&1] || %{}, rows, base, root))
  end

  defp package(package, files, rows, base, root) do
    count = files |> Map.values() |> Enum.map(&length/1) |> Enum.sum()
    row = rows[package] || 0

    raised(package, row, base) ++
      cond do
        count > row ->
          where = if base, do: added(files, base.tree, root), else: lines_of(files)

          for {file, line} <- if(where == [], do: lines_of(files), else: where) do
            %{
              file: file,
              line: line,
              message:
                "#{package} has #{count} unauthorized calls over its row of #{row}: #{@fix}"
            }
          end

        count < row ->
          [
            note(
              "the row for #{package} is #{row}, above its #{count} calls: lower it to #{count}"
            )
          ]

        true ->
          []
      end
  end

  defp raised(_package, _row, nil), do: []

  defp raised(package, row, base) do
    case base.rows do
      %{^package => old} when row > old ->
        [note("the row for #{package} rose from #{old} to #{row}: a row only falls")]

      _ ->
        []
    end
  end

  defp note(message), do: %{file: @ceiling, line: nil, message: message}

  defp base(root) do
    with {:ok, tree} <- AtBase.tree(root),
         true <- File.regular?(Path.join(tree, @ceiling)) do
      %{tree: tree, rows: rows(tree)}
    else
      _none -> nil
    end
  end

  defp lines_of(files),
    do: for({file, lines} <- Enum.sort(files), line <- lines, do: {file, line})

  defp added(files, tree, root) do
    for {file, lines} <- Enum.sort(files),
        text = text(root, file),
        kept = Enum.map(lines_in(tree, file), &String.trim(Enum.at(text(tree, file), &1 - 1))),
        {line, _} <- lines |> new_lines(text, kept),
        do: {file, line}
  end

  defp new_lines(lines, text, kept) do
    {found, _} =
      Enum.reduce(lines, {[], kept}, fn line, {found, kept} ->
        said = String.trim(Enum.at(text, line - 1))

        if said in kept,
          do: {found, List.delete(kept, said)},
          else: {[{line, said} | found], kept}
      end)

    Enum.reverse(found)
  end

  defp text(root, file) do
    case File.read(Path.join(root, file)) do
      {:ok, source} -> String.split(source, "\n")
      {:error, _} -> []
    end
  end

  defp lines_in(root, file) do
    if File.regular?(Path.join(root, file)), do: calls(Path.join(root, file)), else: []
  end

  defp counts(root) do
    for file <- listed(root, [lib()], excluded: true),
        lines = lines(root, file, "unauthorized_calls", &calls_in/1),
        lines != [],
        ["packages", package | _] = Path.split(file),
        reduce: %{} do
      counts -> Map.update(counts, package, %{file => lines}, &Map.put(&1, file, lines))
    end
  end

  defp calls(path), do: path |> File.read!() |> calls_in()

  defp calls_in(source) do
    case Code.string_to_quoted(source, literal_encoder: &{:ok, {:__block__, &2, [&1]}}) do
      {:ok, ast} ->
        ast
        |> Macro.prewalk([], fn
          {{:__block__, meta, [:authorize?]}, {:__block__, _, [false]}} = node, lines ->
            {node, [meta[:line] | lines]}

          {:authorize?, meta, [{:__block__, _, [false]}]} = node, lines ->
            {node, [meta[:line] | lines]}

          {{:., _, [{:__aliases__, _, [:Keyword]}, fun]}, meta, args} = node, lines
          when fun in [:put, :put_new] and is_list(args) ->
            if put_false?(args), do: {node, [meta[:line] | lines]}, else: {node, lines}

          node, lines ->
            {node, lines}
        end)
        |> elem(1)
        |> Enum.reverse()

      {:error, _} ->
        []
    end
  end

  defp put_false?(args) do
    Enum.any?(Enum.chunk_every(args, 2, 1, :discard), fn
      [{:__block__, _, [:authorize?]}, {:__block__, _, [false]}] -> true
      _ -> false
    end)
  end

  defp rows(root) do
    case File.read(Path.join(root, @ceiling)) do
      {:ok, text} ->
        for line <- String.split(text, "\n"),
            [package, count] <- [line |> String.replace(~r/\s*#.*/, "") |> String.split()],
            {n, ""} <- [Integer.parse(count)],
            into: %{},
            do: {package, n}

      {:error, _} ->
        %{}
    end
  end
end
