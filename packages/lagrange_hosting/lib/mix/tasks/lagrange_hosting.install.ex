if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeHosting.Install do
    use Boundary, top_level?: true, check: [in: false, out: false]
    @example "mix igniter.install lagrange_hosting"
    @moduledoc """
    Registers `Lagrange.Hosting.Extension` in the product's `extensions` section and writes its
    config keys the product does not set (`platform/FR-074`). A second run
    changes nothing. The product then names its `Lagrange.Hosting.Product`
    port in the entry's `options:`.

    It adds `&Lagrange.Hosting.Release.sandbox_boot/1` after `:assemble` in
    the release's `steps:` in `mix.exs`, once, and names the step in a notice
    when it finds no such list (`hosting/FR-009`).

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Installs hosting into a Lagrange product"

    use Igniter.Mix.Task

    alias Igniter.Code.Common
    alias Sourceror.Zipper

    @step "&Lagrange.Hosting.Release.sandbox_boot/1"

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
      |> boot_step()
    end

    defp boot_step(igniter) do
      igniter = Igniter.include_existing_file(igniter, "mix.exs")

      if String.contains?(mix(igniter), @step) do
        igniter
      else
        igniter
        |> Igniter.update_elixir_file("mix.exs", &add_step/1)
        |> boot_notice()
      end
    end

    defp boot_notice(igniter) do
      if String.contains?(mix(igniter), @step) do
        igniter
      else
        Igniter.add_notice(
          igniter,
          "mix.exs declares no release with steps: [:assemble, ...]; add #{@step} " <>
            "after :assemble in the release that boots sandboxes (hosting/FR-009)"
        )
      end
    end

    defp add_step(zipper) do
      with {:ok, steps} <- Common.move_to(zipper, &assemble?/1),
           {:ok, assemble} <- assemble(steps) do
        {:ok, Zipper.insert_right(assemble, Sourceror.parse_string!(@step))}
      else
        _ -> {:ok, zipper}
      end
    end

    defp assemble?(%Zipper{node: {{:__block__, _, [:steps]}, _}} = zipper),
      do: match?({:ok, _}, assemble(zipper))

    defp assemble?(_zipper), do: false

    defp assemble(steps) do
      steps
      |> Zipper.down()
      |> Zipper.right()
      |> Igniter.Code.List.move_to_list_item(&Common.nodes_equal?(&1, :assemble))
    end

    defp mix(igniter),
      do: igniter.rewrite |> Rewrite.source!("mix.exs") |> Rewrite.Source.get(:content)
  end
end
