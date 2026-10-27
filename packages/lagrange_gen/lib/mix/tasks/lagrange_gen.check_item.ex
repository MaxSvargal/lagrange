defmodule Mix.Tasks.LagrangeGen.CheckItem do
  use Boundary, classify_to: LagrangeGen
  @example "mix lagrange_gen.check_item packages/lagrange_payments"
  @moduledoc """
  Checks a runtime package for the catalog (`design/FR-319`): nothing under
  its `lib/` defines a page (a LiveView, a controller or a `.heex`
  template), and it has its `usage-rules.md`. Pages belong to generators,
  which write them into the application that then owns them.

  ```bash
  #{@example}
  ```
  """
  @shortdoc "Checks that a runtime package defines no page and has usage rules"

  use Mix.Task

  @page_modules [Phoenix.LiveView, Phoenix.LiveComponent, Phoenix.Controller]
  @page_kinds [:live_view, :live_component, :controller]

  @impl Mix.Task
  def run([dir]) do
    problems = usage_rules(dir) ++ pages(dir)

    if problems != [] do
      Mix.raise(
        "#{dir} is not a catalog runtime package:\n" <>
          Enum.map_join(problems, "\n", &("  * " <> &1))
      )
    end

    Mix.shell().info("#{dir} defines no page and has its usage rules.")
  end

  def run(_argv), do: Mix.raise("Usage: mix lagrange_gen.check_item <package dir>")

  defp usage_rules(dir) do
    if File.regular?(Path.join(dir, "usage-rules.md")),
      do: [],
      else: ["usage-rules.md is missing"]
  end

  defp pages(dir) do
    lib = Path.join(dir, "lib")

    templates =
      for path <- Path.wildcard(Path.join(lib, "**/*.heex")),
          do: "#{Path.relative_to(path, dir)} is a HEEx template"

    modules =
      for path <- Path.wildcard(Path.join(lib, "**/*.ex")),
          {module, kind} <- page_modules(File.read!(path)),
          do: "#{inspect(module)} is a #{kind} (#{Path.relative_to(path, dir)})"

    modules ++ templates
  end

  defp page_modules(source) do
    case Code.string_to_quoted(source) do
      {:ok, ast} ->
        {_ast, found} = Macro.prewalk(ast, [], &collect/2)
        Enum.reverse(found)

      {:error, _reason} ->
        []
    end
  end

  defp collect({:defmodule, _meta, [name, [do: body]]} = node, found) do
    case page_kind(body) do
      nil -> {node, found}
      kind -> {node, [{Macro.expand(name, __ENV__), kind} | found]}
    end
  end

  defp collect(node, found), do: {node, found}

  defp page_kind(body) do
    {_body, kind} =
      Macro.prewalk(body, nil, fn
        {:defmodule, _meta, _args}, kind ->
          {:ok, kind}

        {:use, _meta, [module | options]} = node, nil ->
          {node, kind(Macro.expand(module, __ENV__), options)}

        node, kind ->
          {node, kind}
      end)

    kind
  end

  defp kind(module, _options) when module in @page_modules,
    do: module |> Module.split() |> List.last() |> label()

  defp kind(_module, [kind | _rest]) when kind in @page_kinds,
    do: kind |> Atom.to_string() |> Macro.camelize() |> label()

  defp kind(_module, _options), do: nil

  defp label("LiveView"), do: "LiveView"
  defp label("LiveComponent"), do: "LiveComponent"
  defp label(_controller), do: "controller"
end
