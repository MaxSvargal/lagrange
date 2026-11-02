if Code.ensure_loaded?(Igniter) do
  defmodule Lagrange.Product.Installer do
    @moduledoc """
    What an extension's `<package>.install` task writes into a product
    (`platform/FR-074`): the extension in the declaration's `extensions`
    section and `lagrange_routes()` in a shell router that lacks it when the
    extension has routes. A default stays in its package; a required key with
    none that the product does not set is named in a notice. A second run
    changes nothing.
    """

    alias Igniter.Code.Common
    alias Igniter.Code.Function
    alias Igniter.Project.Config

    @config_files ~w(config.exs runtime.exs dev.exs test.exs prod.exs)

    @doc "Registers `extension` in the product, mounts its routes and names the keys it requires."
    @spec install(Igniter.t(), module()) :: Igniter.t()
    def install(igniter, extension) do
      igniter
      |> register(extension)
      |> required_keys(extension)
      |> routes(extension)
    end

    defp product(igniter) do
      {igniter, modules} =
        Igniter.Project.Module.find_all_matching_modules(igniter, fn _module, zipper ->
          match?({:ok, _}, Igniter.Code.Module.move_to_use(zipper, Lagrange.Product))
        end)

      {igniter, modules |> Enum.sort() |> List.first()}
    end

    defp register(igniter, extension) do
      case product(igniter) do
        {igniter, nil} ->
          Igniter.add_warning(
            igniter,
            "No module uses Lagrange.Product. Register #{inspect(extension)} in the product " <>
              "declaration's `extensions` section by hand."
          )

        {igniter, product} ->
          Igniter.Project.Module.find_and_update_module!(
            igniter,
            product,
            &add_entry(&1, extension)
          )
      end
    end

    defp add_entry(zipper, extension) do
      with {:ok, section} <-
             Function.move_to_function_call_in_current_scope(zipper, :extensions, 1),
           {:ok, body} <- Common.move_to_do_block(section) do
        case Function.move_to_function_call_in_current_scope(
               body,
               :extension,
               [1, 2],
               &Function.argument_equals?(&1, 0, extension)
             ) do
          {:ok, _registered} -> {:ok, zipper}
          :error -> {:ok, Common.add_code(body, "extension(#{inspect(extension)})")}
        end
      else
        _absent -> {:ok, Common.add_code(zipper, section(extension))}
      end
    end

    defp section(extension) do
      entries =
        for module <-
              Enum.uniq(
                Enum.filter(
                  Lagrange.Platform.Application.default_extensions(),
                  &Code.ensure_loaded?/1
                ) ++ [extension]
              ),
            do: "  extension(#{inspect(module)})\n"

      "extensions do\n#{entries}end\n"
    end

    defp required_keys(igniter, extension) do
      for {app, key, schema} <- Lagrange.Extension.get(extension, :config_keys),
          {option, spec} <- schema,
          required?(spec),
          path = if(key, do: [key, option], else: [option]),
          not Enum.any?(@config_files, &Config.configures_key?(igniter, &1, app, path)),
          reduce: igniter do
        igniter -> Igniter.add_notice(igniter, required_notice(app, key, option, spec))
      end
    end

    defp required?(spec) do
      not Keyword.has_key?(spec, :default) and
        (spec[:required] == true or Keyword.get(spec, :required_in, []) != [])
    end

    defp required_notice(app, key, option, spec) do
      row = Enum.map_join(List.wrap(key), &"#{inspect(&1)}, ")
      from = if spec[:variable], do: " or the variable `#{spec[:variable]}`", else: ""

      "#{inspect(app)} requires `config #{inspect(app)}, #{row}#{option}:`#{from}, which this product does not set."
    end

    defp routes(igniter, extension) do
      if Lagrange.Extension.get(extension, :routes) == nil do
        igniter
      else
        {igniter, routers} = Igniter.Libs.Phoenix.list_routers(igniter)
        Enum.reduce(routers, igniter, &mount/2)
      end
    end

    defp mount(router, igniter) do
      Igniter.Project.Module.find_and_update_module!(igniter, router, fn zipper ->
        cond do
          match?(
            {:ok, _},
            Function.move_to_function_call_in_current_scope(zipper, :lagrange_routes, [0, 1])
          ) ->
            {:ok, zipper}

          match?(
            {:ok, _},
            Function.move_to_function_call_in_current_scope(zipper, :shell_pipelines, 1)
          ) ->
            {:ok, Common.add_code(zipper, "lagrange_routes()")}

          true ->
            {:warning,
             "#{inspect(router)} has no `shell_pipelines`; mount the extension's routes with " <>
               "`import LagrangeWeb.Shell.Router`, `shell_pipelines otp_app: :lagrange_kernel` " <>
               "and `lagrange_routes()`."}
        end
      end)
    end
  end
end
