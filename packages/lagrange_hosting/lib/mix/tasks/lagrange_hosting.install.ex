if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeHosting.Install do
    use Boundary, top_level?: true, check: [in: false, out: false]
    @example "mix igniter.install lagrange_hosting"
    @moduledoc """
    Registers `Lagrange.Hosting.Extension` in the product's `extensions` section and writes its
    config keys the product does not set (`platform/FR-074`). A second run
    changes nothing. The product then names its `Lagrange.Hosting.Product`
    port in the entry's `options:`.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Installs hosting into a Lagrange product"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task),
      do: %Igniter.Mix.Task.Info{group: :lagrange, example: @example}

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      igniter
      |> Lagrange.Product.Installer.install(Lagrange.Hosting.Extension)
      |> Igniter.add_notice(
        "Hosting reaches the product through its port: register it as " <>
          "`extension(Lagrange.Hosting.Extension, options: [product: MyProduct.HostingPort])`."
      )
    end
  end
end
