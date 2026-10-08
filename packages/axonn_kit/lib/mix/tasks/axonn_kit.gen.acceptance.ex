if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.AxonnKit.Gen.Acceptance do
    @example "mix axonn_kit.gen.acceptance adding_a_task --page /"
    @moduledoc """
    Adds an acceptance test: a visitor's walk through the application, written
    in what the visitor reads, fills in and clicks, never in selectors. It
    starts on `--page` (default `/`) for the scenario to be written into.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Adds an acceptance test a scenario is written into"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{
        group: :axonn_kit,
        example: @example,
        positional: [:name],
        schema: [page: :string],
        defaults: [page: "/"]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      name = Macro.underscore(igniter.args.positional.name)
      page = "/" <> String.trim(igniter.args.options[:page], "/")
      module = Module.concat([Acceptance, AxonnKit.camelize(name) <> "Test"])

      AxonnKit.create_module(
        igniter,
        module,
        """
        defmodule #{inspect(module)} do
          use ExUnit.Case, async: false

          import PhoenixTest

          setup do
            :ok = Ecto.Adapters.SQL.Sandbox.checkout(#{inspect(AxonnKit.repo(igniter))})
            Ecto.Adapters.SQL.Sandbox.mode(#{inspect(AxonnKit.repo(igniter))}, {:shared, self()})
          end

          test #{inspect(AxonnKit.humanize(name))} do
            Phoenix.ConnTest.build_conn()
            |> visit(#{inspect(page)})
            |> assert_path(#{inspect(page)})
          end
        end
        """,
        :test
      )
    end
  end
end
