if Code.ensure_loaded?(Igniter) do
  defmodule Lagrange.Product.Upgrade do
    @moduledoc """
    What a package's `<package>.upgrade <from> <to>` task applies to a product
    (`platform/FR-075`): each step keyed to the framework commit that made its
    change, run when the commit lies between the two refs. A ref git cannot
    place counts as between, since every step changes nothing on a product it
    already holds.
    """

    alias Sourceror.Zipper

    @doc """
    Applies each `{commit, step}` whose commit `to` holds and `from` does not,
    as the framework `checkout` (default `deps/lagrange`) places them.
    """
    @spec run(
            Igniter.t(),
            String.t(),
            String.t(),
            [{String.t(), (Igniter.t() -> Igniter.t())}],
            Path.t() | nil
          ) ::
            Igniter.t()
    def run(igniter, from, to, steps, checkout \\ nil) do
      igniter = include_sources(igniter)
      checkout = checkout || "deps/lagrange"

      for {commit, step} <- steps,
          ancestor?(checkout, commit, from) != true,
          ancestor?(checkout, commit, to) != false,
          reduce: igniter do
        igniter -> step.(igniter)
      end
    end

    @doc false
    @spec rename(Igniter.t(), [{module(), module()}]) :: Igniter.t()
    def rename(igniter, pairs),
      do:
        Enum.reduce(pairs, igniter, fn {old, new}, acc ->
          Igniter.Refactors.Rename.rename_module(acc, old, new)
        end)

    @doc """
    Moves each of `keys` from `:lagrange_platform` to `app` wherever the two
    stand side by side: `config`, `Application.*_env` and tuples naming the
    key's place, and a `config :lagrange_platform` list holding moved keys only.
    """
    @spec move_config(Igniter.t(), [module() | atom()], atom()) :: Igniter.t()
    def move_config(igniter, keys, app) do
      names = MapSet.new(keys, &inspect/1)
      update_sources(igniter, &Zipper.update(&1, fn node -> move(node, names, app) end))
    end

    @doc false
    @spec remove_config(Igniter.t(), atom()) :: Igniter.t()
    def remove_config(igniter, key), do: update_sources(igniter, &drop_key(&1, key))

    defp ancestor?(checkout, commit, ref) do
      case System.cmd("git", ["-C", checkout, "merge-base", "--is-ancestor", commit, ref],
             stderr_to_stdout: true
           ) do
        {_out, 0} -> true
        {_out, 1} -> false
        _unknown -> nil
      end
    end

    defp include_sources(igniter) do
      for app <- Map.values(Mix.Project.apps_paths() || %{}),
          reduce: Igniter.include_all_elixir_files(igniter) do
        igniter ->
          Igniter.include_glob(igniter, Path.join(app, "{lib,test,config}/**/*.{ex,exs}"))
      end
    end

    defp update_sources(igniter, visit) do
      igniter = include_sources(igniter)

      for source <- Rewrite.sources(igniter.rewrite),
          path = Rewrite.Source.get(source, :path),
          String.ends_with?(path, [".ex", ".exs"]),
          reduce: igniter do
        igniter -> Igniter.update_elixir_file(igniter, path, &{:ok, Zipper.traverse(&1, visit)})
      end
    end

    defp move({:__block__, meta, [{left, right}]}, names, app),
      do: {:__block__, meta, [List.to_tuple(moved([left, right], names, app))]}

    defp move({form, meta, args}, names, app) when is_list(args),
      do: {form, meta, moved(args, names, app)}

    defp move(node, _names, _app), do: node

    defp moved([{:__block__, meta, [:lagrange_platform]}, key | rest], names, app) do
      if moved_key?(key, names),
        do: [{:__block__, meta, [app]}, key | rest],
        else: [{:__block__, meta, [:lagrange_platform]} | moved([key | rest], names, app)]
    end

    defp moved([node | rest], names, app), do: [node | moved(rest, names, app)]
    defp moved([], _names, _app), do: []

    defp moved_key?([_ | _] = pairs, names),
      do:
        Enum.all?(pairs, &match?({_key, _value}, &1)) and
          Enum.all?(pairs, &moved_key?(elem(&1, 0), names))

    defp moved_key?(key, names), do: MapSet.member?(names, name(key))

    defp name({:__aliases__, _meta, parts}), do: Enum.map_join(parts, ".", &Atom.to_string/1)
    defp name({:__block__, _meta, [key]}) when is_atom(key), do: inspect(key)
    defp name(_node), do: nil

    defp drop_key(
           %Zipper{
             node:
               {:config, _, [{:__block__, _, [:lagrange_platform]}, {:__block__, _, [key]}, _]}
           } = zipper,
           key
         ),
         do: Zipper.remove(zipper)

    defp drop_key(
           %Zipper{node: {:config, meta, [{:__block__, _, [:lagrange_platform]} = app, pairs]}} =
             zipper,
           key
         ) do
      case pairs do
        [_ | _] ->
          case Enum.reject(pairs, &match?({{:__block__, _, [^key]}, _}, &1)) do
            ^pairs -> zipper
            [] -> Zipper.remove(zipper)
            kept -> Zipper.replace(zipper, {:config, meta, [app, kept]})
          end

        _other ->
          zipper
      end
    end

    defp drop_key(zipper, _key), do: zipper
  end
end
