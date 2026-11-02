defmodule Lagrange.Product.NamedModules do
  @moduledoc """
  Each framework name a product's shipped source holds and no compiled framework
  code knows (`platform/FR-073`). A bare name in a supervisor's child list or a
  config value compiles without a warning and crashes at boot, so a pin that
  removes a module is found here, from the source and the build, by
  `mix lagrange.doctor`. A release holds no source and skips it.
  """

  alias Lagrange.Product.Wiring

  @shipped_config ~w(config/config.exs config/prod.exs config/runtime.exs)

  @doc false
  @spec absent(Path.t(), Path.t()) :: [Wiring.finding()]
  def absent(root, build_path) do
    known = known(build_path)

    for path <- Wiring.sources(root),
        shipped?(path),
        {:ok, ast} <- [root |> Path.join(path) |> File.read!() |> Wiring.parse()],
        {line, name} <- framework_names(ast),
        not MapSet.member?(known, name),
        uniq: true do
      {path, line, "names #{name}, which no compiled framework code knows"}
    end
  end

  defp shipped?(path) do
    case Path.split(path) do
      ["lib" | _rest] -> true
      ["apps", _app, "lib" | _rest] -> true
      _other -> path in @shipped_config
    end
  end

  # A name in the atom table of framework code: a module, or a process name or
  # config key that code reads. A namespace an `alias` opens counts through its
  # modules. An atom held only in a literal is not in the table.
  defp known(build_path) do
    for beam <-
          Path.wildcard(Path.join([build_path, "lib", "*", "ebin", "Elixir.Lagrange*.beam"])),
        {:ok, {_module, [atoms: atoms]}} <- [:beam_lib.chunks(String.to_charlist(beam), [:atoms])],
        {_index, atom} <- atoms,
        "Elixir.Lagrange" <> _rest = name <- [Atom.to_string(atom)],
        parts = name |> String.split(".") |> tl(),
        depth <- 1..length(parts),
        into: MapSet.new(),
        do: parts |> Enum.take(depth) |> Enum.join(".")
  end

  defp framework_names(ast) do
    {_ast, names} =
      Macro.prewalk(ast, [], fn
        {:if, _, [condition | _rest]} = node, names ->
          if Enum.any?(Macro.prewalker(condition), &compile_switch?/1),
            do: {nil, names},
            else: {node, names}

        {{:., _, [{:__aliases__, _, prefix}, :{}]}, _, inner} = node, names ->
          {node, for({:__aliases__, meta, rest} <- inner, do: {meta, prefix ++ rest}) ++ names}

        {:__aliases__, meta, parts} = node, names ->
          {node, [{meta, parts} | names]}

        node, names ->
          {node, names}
      end)

    for {meta, parts} <- Enum.reverse(names), framework?(parts) do
      {meta[:line] || 1, Enum.join(parts, ".")}
    end
  end

  # A branch a build switch guards may name code only that build compiles, such
  # as a route to a test kit's page.
  defp compile_switch?({{:., _, [{:__aliases__, _, [:Application]}, read]}, _, _args}),
    do: read in [:compile_env, :compile_env!]

  defp compile_switch?({{:., _, [{:__aliases__, _, [:Mix]}, :env]}, _, _args}), do: true
  defp compile_switch?(_node), do: false

  defp framework?([head | _rest] = parts) do
    Enum.all?(parts, &is_atom/1) and String.starts_with?(Atom.to_string(head), "Lagrange")
  end
end
