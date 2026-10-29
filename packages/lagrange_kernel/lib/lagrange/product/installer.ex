if Code.ensure_loaded?(Igniter) do
  defmodule Lagrange.Product.Installer do
    @moduledoc """
    What an extension's `<package>.install` task writes into a product
    (`platform/FR-074`): the extension in the declaration's `extensions`
    section, each `config_keys/0` option with a default the product does not
    set into `config/runtime.exs`, and `lagrange_routes()` in a shell router
    that lacks it when the extension has routes. A second run changes nothing.
    """

    alias Igniter.Code.Common
    alias Igniter.Code.Function
    alias Igniter.Project.Config

    @config_files ~w(config.exs runtime.exs dev.exs test.exs prod.exs)

    @doc "Registers `extension` in the product and writes its config keys and routes."
    @spec install(Igniter.t(), module()) :: Igniter.t()
    def install(igniter, extension) do
      igniter
      |> register(extension)
      |> config_keys(extension)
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

    defp config_keys(igniter, extension) do
      for {app, key, schema} <- Lagrange.Extension.get(extension, :config_keys),
          {option, spec} <- schema,
          Keyword.has_key?(spec, :default),
          not Enum.any?(@config_files, &Config.configures_key?(igniter, &1, app, [key, option])),
          reduce: igniter do
        igniter ->
          Config.configure_new(igniter, "runtime.exs", app, [key, option], spec[:default])
      end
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
               "`import LagrangeWeb.Shell.Router`, `shell_pipelines otp_app: :lagrange_platform` " <>
               "and `lagrange_routes()`."}
        end
      end)
    end
  end
end
