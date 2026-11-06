defmodule LagrangeGen.RestatedDeps do
  @moduledoc """
  The dependencies a product's `mix.exs` files restate that a Lagrange package
  declares (`platform/FR-105`), read from each `mix.exs` without evaluating it.
  A restatement is pinned when either side declares it by `git:`, `github:`,
  `path:` or `override: true`, and blocks; a restated hex range blocks only
  once `@hex_blocks` is `true`. A package's `only:` dependency outside `:prod`,
  its `optional: true` one and another Lagrange package are the product's to name.
  """
  @moduledoc tier: :internal

  @hex_blocks false
  @pins [:git, :github, :path]

  @type restatement :: %{
          dep: atom(),
          file: Path.t(),
          line: pos_integer() | nil,
          owners: [String.t()],
          pinned: boolean()
        }

  @doc """
  The restatements in `mix.exs` and `apps/*/mix.exs` under `root`, against
  `framework`, each Lagrange package's name mapped to its `mix.exs` source.
  """
  @spec restatements(Path.t(), %{String.t() => String.t()}) :: [restatement()]
  def restatements(root, framework) do
    owned =
      for {package, source} <- framework,
          {dep, _requirement, opts} <- declared(source),
          reaches_product?(dep, opts),
          reduce: %{} do
        acc ->
          Map.update(acc, dep, {[package], pinned?(opts)}, fn {owners, pinned} ->
            {[package | owners], pinned or pinned?(opts)}
          end)
      end

    for {file, source} <- product(root),
        {dep, _requirement, opts} <- declared(source),
        {owners, pinned} <- [owned[dep]] do
      %{
        dep: dep,
        file: file,
        line: line(source, dep),
        owners: Enum.sort(owners),
        pinned: pinned or pinned?(opts)
      }
    end
  end

  @doc """
  The dependencies `mix.exs` and `apps/*/mix.exs` under `root` declare.
  """
  @spec product_deps(Path.t()) :: [atom()]
  def product_deps(root) do
    for {_file, source} <- product(root),
        {dep, _requirement, _opts} <- declared(source),
        uniq: true,
        do: dep
  end

  @doc """
  The version requirement of each dependency `mix.exs` and `apps/*/mix.exs`
  under `root` declare, `nil` for one declared without one.
  """
  @spec requirements(Path.t()) :: %{atom() => String.t() | nil}
  def requirements(root) do
    for {_file, source} <- product(root),
        {dep, requirement, _opts} <- declared(source),
        into: %{},
        do: {dep, requirement}
  end

  @doc """
  The Lagrange packages the product under `root` reaches, each name mapped to
  its `mix.exs` source (`platform/FR-131`): each dependency `mix.exs` and
  `apps/*/mix.exs` declare that `read` returns a source for, and each one
  those declare for the product's build, transitively. A package's name
  outside a dependency declaration does not count.
  """
  @spec framework(Path.t(), (atom() -> String.t() | nil)) :: %{String.t() => String.t()}
  def framework(root, read), do: reach(product_deps(root), read, %{})

  @doc "A `framework/2` reader over resolved dependency paths: a package holds an `api.snapshot`."
  @spec resolved(%{atom() => Path.t()}) :: (atom() -> String.t() | nil)
  def resolved(paths) do
    fn dep ->
      with path when is_binary(path) <- paths[dep],
           true <- File.regular?(Path.join(path, "api.snapshot")) do
        File.read!(Path.join(path, "mix.exs"))
      else
        _other -> nil
      end
    end
  end

  @doc "A `framework/2` reader over `packages/` of the git `checkout` at `ref`, holding an `api.snapshot` there."
  @spec at_ref(Path.t(), String.t()) :: (atom() -> String.t() | nil)
  def at_ref(checkout, ref) do
    git = &System.cmd("git", ["-C", checkout | &1], stderr_to_stdout: true)

    fn dep ->
      with {_out, 0} <- git.(["cat-file", "-e", "#{ref}:packages/#{dep}/api.snapshot"]),
           {source, 0} <- git.(["show", "#{ref}:packages/#{dep}/mix.exs"]) do
        source
      else
        _other -> nil
      end
    end
  end

  defp reach([], _read, found), do: found

  defp reach([dep | rest], read, found) do
    name = Atom.to_string(dep)

    case if(Map.has_key?(found, name), do: nil, else: read.(dep)) do
      nil ->
        reach(rest, read, found)

      source ->
        next = for {child, _requirement, opts} <- declared(source), built?(opts), do: child
        reach(next ++ rest, read, Map.put(found, name, source))
    end
  end

  defp product(root) do
    for file <- ["mix.exs" | wildcard(root, Path.join(["apps", "*", "mix.exs"]))],
        do: {file, File.read!(Path.join(root, file))}
  end

  @doc "Whether `restatement` fails the gate."
  @spec blocking?(restatement()) :: boolean()
  def blocking?(restatement), do: restatement.pinned or @hex_blocks

  @doc "What the product deletes, and where."
  @spec message(restatement()) :: String.t()
  def message(%{dep: dep, owners: owners}) do
    "#{dep} is declared by #{sentence(owners)}: delete this line, " <>
      "and add #{inspect(dep)} to extra_applications if the product calls it"
  end

  @doc "`restatement` as `file:line: message`."
  @spec describe(restatement()) :: String.t()
  def describe(restatement),
    do: "#{restatement.file}:#{restatement.line}: #{message(restatement)}"

  defp declared(source) do
    case Code.string_to_quoted(source) do
      {:ok, ast} -> ast |> deps_bodies() |> Enum.flat_map(&specs/1)
      {:error, _syntax} -> []
    end
  end

  defp deps_bodies(ast) do
    {_ast, bodies} =
      Macro.prewalk(ast, [], fn
        {kind, _meta, [{:deps, _, _}, [do: body]]} = node, acc when kind in [:def, :defp] ->
          {node, [body | acc]}

        {:deps, body} = node, acc when is_list(body) ->
          {node, [body | acc]}

        node, acc ->
          {node, acc}
      end)

    bodies
  end

  defp specs(body) do
    {_ast, specs} =
      Macro.prewalk(body, [], fn
        {dep, spec}, acc when is_atom(dep) and dep not in [:do, :else] and is_binary(spec) ->
          {:ok, [{dep, spec, []} | acc]}

        {dep, opts}, acc when is_atom(dep) and dep not in [:do, :else] and is_list(opts) ->
          {:ok, [{dep, nil, opts} | acc]}

        {:{}, _meta, [dep, requirement, opts]}, acc when is_atom(dep) and is_list(opts) ->
          {:ok, [{dep, requirement, opts} | acc]}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(specs)
  end

  defp reaches_product?(dep, opts), do: built?(opts) and not sibling?(dep, option(opts, :path))

  defp built?(opts) do
    only = option(opts, :only)
    option(opts, :optional) != true and (only == nil or :prod in List.wrap(only))
  end

  defp sibling?(dep, path) when is_binary(path),
    do: Path.expand(path, "/packages/package") == "/packages/#{dep}"

  defp sibling?(_dep, _path), do: false

  defp pinned?(opts),
    do: Enum.any?(@pins, &List.keymember?(opts, &1, 0)) or option(opts, :override) == true

  defp option(opts, key) do
    case List.keyfind(opts, key, 0) do
      {^key, value} -> value
      nil -> nil
    end
  end

  defp line(source, dep) do
    case source |> String.split("\n") |> Enum.find_index(&(&1 =~ "{#{inspect(dep)},")) do
      nil -> nil
      index -> index + 1
    end
  end

  defp sentence([one]), do: one

  defp sentence(owners),
    do: Enum.join(Enum.drop(owners, -1), ", ") <> " and " <> List.last(owners)

  defp wildcard(root, glob),
    do: root |> Path.join(glob) |> Path.wildcard() |> Enum.map(&Path.relative_to(&1, root))
end
