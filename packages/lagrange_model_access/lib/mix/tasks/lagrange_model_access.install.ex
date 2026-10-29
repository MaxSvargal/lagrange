if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeModelAccess.Install do
    use Boundary, top_level?: true, check: [in: false, out: false]
    @example "mix igniter.install lagrange_model_access"
    @moduledoc """
    Registers `Lagrange.ModelAccess.Extension` in the product's `extensions` section and writes its
    config keys the product does not set (`platform/FR-074`). A second run
    changes nothing.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Installs model access into a Lagrange product"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task),
      do: %Igniter.Mix.Task.Info{group: :lagrange, example: @example}

    @impl Igniter.Mix.Task
    def igniter(igniter),
      do: Lagrange.Product.Installer.install(igniter, Lagrange.ModelAccess.Extension)
  end
end
