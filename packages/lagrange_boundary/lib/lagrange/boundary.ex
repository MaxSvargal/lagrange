defmodule Lagrange.Boundary do
  @moduledoc """
  `use Boundary` whose `exports:` are read from moduledoc tiers (`platform/FR-144`).

  A module belonging to the boundary is exported when its moduledoc carries
  `tier: :public` or `tier: :extension`. The tiers are read from the sources
  under the package's `lib`, so publishing a module is one edit: its tag.
  A module belongs to the boundary whose name is its longest prefix among the
  boundaries the package declares, as Boundary itself classifies it.

  Takes every `use Boundary` option except `exports:`. A boundary that sets
  `check: [in: false]` exports nothing, as Boundary requires.
  """
  @moduledoc tier: :public

  use Boundary, top_level?: true

  @published [:public, :extension]
  @declarers [[:Boundary], [:Lagrange, :Boundary], [:Lagrange, :Domain]]

  defmacro __using__(opts) do
    if Keyword.has_key?(opts, :exports) do
      raise ArgumentError,
            "use Lagrange.Boundary takes no `exports:`; tag the module `tier: :public` instead"
    end

    boundary = __CALLER__.module
    modules = if checks_in?(opts), do: owned(boundary, lib(__CALLER__.file)), else: []
    files = modules |> Enum.map(& &1.file) |> Enum.uniq()

    opts =
      if checks_in?(opts),
        do: Keyword.put(opts, :exports, exports(boundary, modules)),
        else: opts

    quote do
      for file <- unquote(files), do: @external_resource(file)
      use Boundary, unquote(opts)
    end
  end

  defp exports(boundary, modules) do
    prefix = Module.split(boundary)

    for %{name: name, tier: tier} <- modules,
        name != prefix,
        tier in @published,
        do: name |> Enum.drop(length(prefix)) |> Module.concat()
  end

  defp checks_in?(opts) do
    case Keyword.get(opts, :check, []) do
      check when is_list(check) -> Keyword.get(check, :in, true) != false
      _ -> true
    end
  end

  defp lib(file) do
    file
    |> Path.dirname()
    |> Stream.iterate(&Path.dirname/1)
    |> Enum.find(&(File.regular?(Path.join(&1, "mix.exs")) or Path.dirname(&1) == &1))
    |> Path.join("lib")
  end

  defp owned(boundary, lib) do
    modules = modules(lib)
    boundaries = for %{boundary?: true, name: name} <- modules, do: name

    Enum.filter(modules, &(owner(&1.name, boundaries) == Module.split(boundary)))
  end

  defp owner(parts, boundaries) do
    boundaries
    |> Enum.filter(&List.starts_with?(parts, &1))
    |> Enum.max_by(&length/1, fn -> nil end)
  end

  defp modules(lib) do
    files = Path.wildcard(Path.join(lib, "**/*.ex"))
    key = {__MODULE__, lib, :erlang.phash2(Enum.map(files, &{&1, File.stat!(&1).mtime}))}

    case :persistent_term.get(key, nil) do
      nil ->
        modules = Enum.flat_map(files, &read/1)
        :persistent_term.put(key, modules)
        modules

      modules ->
        modules
    end
  end

  defp read(file) do
    file
    |> File.read!()
    |> Code.string_to_quoted!(file: file)
    |> walk([])
    |> Enum.map(&Map.put(&1, :file, file))
  end

  defp walk({:quote, _, _}, _prefix), do: []

  defp walk({definer, _, [{:__aliases__, _, parts}, [do: body]]}, prefix)
       when definer in [:defmodule, :defprotocol] and is_list(parts) do
    if Enum.all?(parts, &is_atom/1) do
      name = prefix ++ parts
      statements = statements(body)

      [
        %{
          name: Enum.map(name, &Atom.to_string/1),
          tier: tier(statements),
          boundary?: boundary?(statements)
        }
        | walk(body, name)
      ]
    else
      walk(body, prefix)
    end
  end

  defp walk({kind, _, [condition, branches]}, prefix)
       when kind in [:if, :unless] and is_list(branches) do
    case loaded?(condition) do
      nil ->
        walk(branches, prefix)

      held ->
        branches |> Keyword.get(if(held == (kind == :if), do: :do, else: :else)) |> walk(prefix)
    end
  end

  defp walk({left, _, right}, prefix), do: walk(left, prefix) ++ walk(right, prefix)
  defp walk({left, right}, prefix), do: walk(left, prefix) ++ walk(right, prefix)
  defp walk(list, prefix) when is_list(list), do: Enum.flat_map(list, &walk(&1, prefix))
  defp walk(_leaf, _prefix), do: []

  defp loaded?(
         {{:., _, [{:__aliases__, _, [:Code]}, :ensure_loaded?]}, _, [{:__aliases__, _, parts}]}
       ) do
    if Enum.all?(parts, &is_atom/1), do: Code.ensure_loaded?(existing(parts))
  end

  defp loaded?({op, _, [left, right]}) when op in [:and, :&&, :or, :||] do
    with left when is_boolean(left) <- loaded?(left),
         right when is_boolean(right) <- loaded?(right),
         do: if(op in [:and, :&&], do: left and right, else: left or right)
  end

  defp loaded?({op, _, [arg]}) when op in [:not, :!] do
    with held when is_boolean(held) <- loaded?(arg), do: not held
  end

  defp loaded?(_condition), do: nil

  defp existing(parts) do
    Module.safe_concat(parts)
  rescue
    ArgumentError -> nil
  end

  defp tier(statements) do
    docs = for {:@, _, [{:moduledoc, _, [doc]}]} <- statements, do: doc
    meta = Enum.find(docs, [], &Keyword.keyword?/1)

    cond do
      false in docs -> :internal
      meta[:tier] in [:internal, :extension] -> meta[:tier]
      meta[:tier] == :public and not Enum.all?(docs, &Keyword.keyword?/1) -> :public
      true -> :untagged
    end
  end

  defp boundary?(statements) do
    Enum.any?(statements, fn
      {:use, _, [{:__aliases__, _, declarer}, opts]} when declarer in @declarers ->
        not (Keyword.keyword?(opts) and Keyword.has_key?(opts, :classify_to))

      {:use, _, [{:__aliases__, _, declarer}]} when declarer in @declarers ->
        true

      _ ->
        false
    end)
  end

  defp statements({:__block__, _, list}), do: list
  defp statements(single), do: [single]
end
