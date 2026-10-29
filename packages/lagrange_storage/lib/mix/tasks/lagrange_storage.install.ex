if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeStorage.Install do
    use Boundary, classify_to: Lagrange.Storage.Extension
    @example "mix igniter.install lagrange_storage"
    @moduledoc """
    Registers `Lagrange.Storage.Extension` in the product's `extensions` section and writes its
    config keys the product does not set (`platform/FR-074`). A second run
    changes nothing.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Installs storage into a Lagrange product"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task),
      do: %Igniter.Mix.Task.Info{group: :lagrange, example: @example}

    @impl Igniter.Mix.Task
    def igniter(igniter),
      do: Lagrange.Product.Installer.install(igniter, Lagrange.Storage.Extension)
  end
end
