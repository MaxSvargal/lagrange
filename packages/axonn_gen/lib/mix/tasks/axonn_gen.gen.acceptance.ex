if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.AxonnGen.Gen.Acceptance do
    use Boundary, classify_to: AxonnGen
    @example "mix axonn_gen.gen.acceptance adding_a_task --page /"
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
        group: :axonn_gen,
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
      module = Module.concat([Acceptance, AxonnGen.camelize(name) <> "Test"])

      AxonnGen.create_module(
        igniter,
        module,
        """
        defmodule #{inspect(module)} do
          use #{inspect(Module.concat(AxonnGen.web(igniter), ConnCase))}, async: true

          import PhoenixTest

          test #{inspect(AxonnGen.humanize(name))}, %{conn: conn} do
            conn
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
