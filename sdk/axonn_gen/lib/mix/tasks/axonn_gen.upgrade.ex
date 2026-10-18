if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.AxonnGen.Upgrade do
    @example "mix axonn_gen.upgrade 0.1.0 1.0.0"
    @moduledoc """
    Upgrades an application from one SDK version to another
    (`platform/FR-015`). From `axonn_kit` 0.1 to 1.0 it renames every
    `AxonnKit` reference to its `AxonnApp` or `AxonnGen` module, replaces the
    `axonn_kit` dependency with `AxonnGen.dependencies/0` and removes
    `vendor/axonn_kit`. An application with none of these is left as it is.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Upgrades an application to a newer axonn_gen"

    use Igniter.Mix.Task

    @kit Module.concat(["AxonnKit"])
    @to_app [
      {Module.concat(["AxonnKit.Extensions.Migration"]), AxonnApp.Extensions.Migration},
      {Module.concat(["AxonnKit.Probe.Form"]), AxonnApp.Probe.Form},
      {Module.concat(["AxonnKit.Probe"]), AxonnApp.Probe},
      {Module.concat(["AxonnKit.Wiring"]), AxonnApp.Wiring},
      {Module.concat(["AxonnKit.Naming"]), AxonnApp.Naming}
    ]

    @vendor "vendor/axonn_kit"

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{group: :axonn_gen, example: @example, positional: [:from, :to]}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      %{from: from, to: to} = igniter.args.positional
      Igniter.Upgrades.run(igniter, from, to, upgrades(), [])
    end

    @doc "The upgrade steps, by the version they lead to."
    def upgrades, do: %{"1.0.0" => [&from_kit/2]}

    @doc false
    def from_kit(igniter, _opts) do
      igniter
      |> rename(@to_app ++ [{@kit, AxonnGen}])
      |> swap_dependency()
      |> remove_vendored()
    end

    defp rename(igniter, pairs) do
      Enum.reduce(pairs, igniter, fn {old, new}, acc ->
        Igniter.Refactors.Rename.rename_module(acc, old, new)
      end)
    end

    defp swap_dependency(igniter) do
      case Igniter.Project.Deps.get_dep(igniter, :axonn_kit) do
        {:ok, entry} when is_binary(entry) ->
          missing =
            Enum.filter(AxonnGen.dependencies(), fn dep ->
              name = dep |> Code.eval_string() |> elem(0) |> elem(0)
              Igniter.Project.Deps.get_dep(igniter, name) == {:ok, nil}
            end)

          igniter
          |> Igniter.Project.Deps.remove_dep(:axonn_kit)
          |> Igniter.update_elixir_file("mix.exs", &append_dependencies(&1, missing))

        _absent ->
          igniter
      end
    end

    defp append_dependencies(zipper, sources) do
      with {:ok, zipper} <- Igniter.Code.Module.move_to_module_using(zipper, Mix.Project),
           {:ok, zipper} <- Igniter.Code.Function.move_to_defp(zipper, :deps, 0),
           zipper = Sourceror.Zipper.rightmost(zipper),
           true <- Igniter.Code.List.list?(zipper) do
        Enum.reduce(sources, {:ok, zipper}, fn source, {:ok, zipper} ->
          Igniter.Code.List.append_to_list(zipper, Sourceror.parse_string!(source))
        end)
      else
        _ ->
          {:warning,
           "deps/0 in mix.exs does not end in a list; add #{Enum.join(sources, " and ")} to it by hand."}
      end
    end

    defp remove_vendored(igniter) do
      @vendor
      |> Path.join("**/*")
      |> Path.wildcard(match_dot: true)
      |> Enum.filter(&File.regular?/1)
      |> Enum.reduce(igniter, &Igniter.rm(&2, &1))
    end
  end
end
