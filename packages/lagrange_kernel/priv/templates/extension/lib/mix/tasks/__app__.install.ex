if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.MyApp.Install do
    @example "mix igniter.install my_app"
    @moduledoc """
    Registers `MyApp.Extension` in the product's `extensions` section
    and writes its config keys the product does not set. A second run changes
    nothing.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Installs my_app into a Lagrange product"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task),
      do: %Igniter.Mix.Task.Info{group: :lagrange, example: @example}

    @impl Igniter.Mix.Task
    def igniter(igniter), do: Lagrange.Product.Installer.install(igniter, MyApp.Extension)
  end
end
