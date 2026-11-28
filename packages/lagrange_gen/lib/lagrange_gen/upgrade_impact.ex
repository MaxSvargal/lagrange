defmodule LagrangeGen.UpgradeImpact do
  @moduledoc """
  What a pin bump takes from the product (`platform/FR-100`): each row the
  packages' `api.snapshot` files drop between two refs that a product file
  names, with those files and whether an upgrader's `covers:` lists it.

  A row is named by text, without compiling the product: a module by its full
  name, a function or callback by `Module.name`, an event by its list, a task
  by its name, a DSL row by its extension and its last word. An alias hides a
  name from it.
  """
  @moduledoc tier: :internal

  @sources "{lib,test,config,priv}/**/*.{ex,exs,heex}"

  # ⚠️ Called by `mix lagrange.upgrade --dry-run` alone.
  @doc false
  @spec rows([String.t()], [String.t()], [Path.t()]) :: [
          %{row: String.t(), files: [Path.t()], covered: boolean()}
        ]
  def rows(dropped, upgraders, roots) do
    covered = Enum.flat_map(upgraders, &covers/1)

    files =
      for root <- roots,
          path <- [Path.join(root, "mix.exs") | Path.wildcard(Path.join(root, @sources))],
          File.regular?(path),
          do: {Path.relative_to_cwd(Path.expand(path)), File.read!(path)}

    for row <- Enum.uniq(dropped),
        patterns = patterns(row),
        patterns != [],
        named = for({path, source} <- files, Enum.all?(patterns, &(source =~ &1)), do: path),
        named != [],
        do: %{row: row, files: Enum.sort(named), covered: row in covered}
  end

  defp covers(source) do
    case Code.string_to_quoted(source) do
      {:ok, ast} ->
        ast
        |> Macro.prewalk([], fn
          {:covers, rows} = node, acc when is_list(rows) ->
            {node, acc ++ Enum.filter(rows, &is_binary/1)}

          node, acc ->
            {node, acc}
        end)
        |> elem(1)

      {:error, _reason} ->
        []
    end
  end

  defp patterns("module " <> module), do: [module(module)]
  defp patterns("fun " <> mfa), do: with({module, name} <- split(mfa), do: [call(module, name)])
  defp patterns("event " <> event), do: [event(event)]
  defp patterns("task " <> task), do: [word(task)]

  defp patterns("callback " <> mfa) do
    with {module, name} <- split(mfa),
         do: [module(module), ~r/\bdef\s+#{Regex.escape(name)}(?![\w?!])/]
  end

  defp patterns("dsl " <> dsl) do
    case String.split(dsl, " ", parts: 3) do
      [extension, _kind, path] ->
        [module(extension), word(path |> String.split(".") |> List.last())]

      _other ->
        []
    end
  end

  defp patterns(_row), do: []

  defp split(mfa) do
    case Regex.run(~r{^(.+)\.([^.]+)/\d+$}, mfa) do
      [_mfa, module, name] -> {module, name}
      nil -> []
    end
  end

  defp module(module), do: ~r/(?<![\w.])#{Regex.escape(module)}(?!\w|\.[A-Z])/
  defp call(module, name), do: ~r/(?<![\w.])#{Regex.escape(module <> "." <> name)}(?![\w?!])/
  defp word(word), do: ~r/(?<![\w.])#{Regex.escape(word)}(?![\w.])/

  defp event(event) do
    atoms = for [atom] <- Regex.scan(~r/:[\w?!]+/, event), do: Regex.escape(atom)
    ~r/\[\s*#{Enum.join(atoms, ~S"\s*,\s*")}\s*\]/
  end
end
