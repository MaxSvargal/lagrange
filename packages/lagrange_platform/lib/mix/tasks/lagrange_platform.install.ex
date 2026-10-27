if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.LagrangePlatform.Install do
  use Boundary, classify_to: Lagrange.Platform.Release
    @example "mix igniter.new my_product --install lagrange_platform"
    @moduledoc """
    Makes the project a starter product (`platform/FR-065`): the product
    declaration, the platform boot, a repo, the `Note` resource and the
    `summarize` pipeline with one role, its migration and tests that drive
    the pipeline with the model-access fake. Its files are
    `Lagrange.Platform.Starter.files/2`; `mix.exs`, the config and
    `test/test_helper.exs` are replaced.

    `--packages DIR` takes the framework's packages by path from `DIR`,
    relative to the project, instead of from Hex.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Makes the project a starter Lagrange product"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{group: :lagrange, example: @example, schema: [packages: :string]}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      app = igniter |> Igniter.Project.Application.app_name() |> to_string()

      app
      |> Lagrange.Platform.Starter.files(packages: igniter.args.options[:packages])
      |> Enum.reduce(igniter, fn {path, contents}, igniter ->
        Igniter.create_or_update_file(igniter, path, contents, fn source ->
          Rewrite.Source.update(source, :content, contents)
        end)
      end)
    end
  end
end
