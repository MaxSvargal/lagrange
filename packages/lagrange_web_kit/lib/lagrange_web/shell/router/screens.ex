defmodule LagrangeWeb.Shell.Router.Screens do
  @moduledoc """
  The screens `LagrangeWeb.Shell.Router.lagrange_screens/1` mounts
  (`web-shell/FR-427`, `web-shell/FR-429`): every module under the given
  source directories whose body calls `use LagrangeWeb.Screen`, compiled,
  with no two sharing a `key` or holding overlapping paths.
  """
  @moduledoc tier: :internal, facade: "LagrangeWeb.Shell.Router"

  @doc "The `.ex` files under `dirs` that declare a screen, sorted."
  @spec files([Path.t()]) :: [Path.t()]
  def files(dirs) do
    dirs
    |> Enum.flat_map(&Path.wildcard(Path.join(&1, "**/*.ex")))
    |> Enum.filter(&(&1 |> File.read!() |> String.contains?("LagrangeWeb.Screen")))
    |> Enum.filter(&(modules(&1) != []))
    |> Enum.sort()
  end

  @doc """
  The screens declared in `files`, each compiled, as `LagrangeWeb.Screen.t()`
  with its `title`. Raises naming both screens on a shared key or an
  overlapping path.
  """
  @spec load([Path.t()]) :: [map()]
  def load(files) do
    screens =
      files
      |> Enum.flat_map(&modules/1)
      |> Enum.map(fn module ->
        Code.ensure_compiled!(module)
        Map.put(module.__screen__(), :title, module.plural_name())
      end)

    for {a, b} <- pairs(screens) do
      cond do
        a.key == b.key ->
          raise ArgumentError,
                "#{inspect(a.module)} and #{inspect(b.module)} both declare the screen key #{inspect(a.key)}"

        overlap?(a.path, b.path) ->
          raise ArgumentError,
                "#{inspect(a.module)} (#{a.path}) and #{inspect(b.module)} (#{b.path}) declare overlapping paths"

        true ->
          :ok
      end
    end

    screens
  end

  @doc "Whether one path is a prefix of the other, a `:param` segment matching any."
  @spec overlap?(String.t(), String.t()) :: boolean()
  def overlap?(a, b) do
    a = String.split(a, "/", trim: true)
    b = String.split(b, "/", trim: true)

    a
    |> Enum.zip(b)
    |> Enum.all?(fn {x, y} -> x == y or param?(x) or param?(y) end)
  end

  defp param?(segment), do: String.starts_with?(segment, [":", "*"])

  defp pairs(list) do
    for {a, i} <- Enum.with_index(list), {b, j} <- Enum.with_index(list), i < j, do: {a, b}
  end

  defp modules(file) do
    file
    |> File.read!()
    |> Code.string_to_quoted!(file: file)
    |> screens([])
  end

  defp screens({:defmodule, _, [{:__aliases__, _, name}, [do: body]]}, parent) do
    module = parent ++ name
    statements = block(body)
    own = if Enum.any?(statements, &screen_use?/1), do: [Module.concat(module)], else: []
    own ++ Enum.flat_map(statements, &screens(&1, module))
  end

  defp screens({:__block__, _, statements}, parent),
    do: Enum.flat_map(statements, &screens(&1, parent))

  defp screens(_ast, _parent), do: []

  defp block({:__block__, _, statements}), do: statements
  defp block(statement), do: [statement]

  defp screen_use?({:use, _, [{:__aliases__, _, [:LagrangeWeb, :Screen]} | _]}), do: true
  defp screen_use?(_statement), do: false
end
