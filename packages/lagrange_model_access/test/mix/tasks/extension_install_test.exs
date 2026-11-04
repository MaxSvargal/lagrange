defmodule Mix.Tasks.ExtensionInstallTest do
  @moduledoc "An extension installs in one idempotent command (`platform/FR-074`)."
  # Sync: node_global -- Igniter's project build disturbs the shared Mix and code state the async suites read.
  use ExUnit.Case, async: false

  import Igniter.Test

  alias Lagrange.Product.Info

  @without_storage """
  defmodule Test.Product do
    use Lagrange.Product

    identity do
      name("Test")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.ModelAccess.Extension)
      extension(Lagrange.Billing.Extension)
    end
  end
  """

  @no_section """
  defmodule Test.Product do
    use Lagrange.Product

    identity do
      name("Test")
      currency(:usd)
    end
  end
  """

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_engine, %{
      Lagrange.Engine.Roles.Model =>
        Keyword.put(
          Lagrange.Engine.Config.of(Lagrange.Engine.Roles.Model),
          :verify_at_boot?,
          false
        )
    })

    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{
      ash_domains: Lagrange.Config.ash_domains(:lagrange_model_access)
    })
  end

  defp install(product, task \\ "lagrange_storage.install") do
    Igniter.compose_task(test_project(files: %{"lib/test/product.ex" => product}), task, [])
  end

  defp compiled(igniter, name) do
    source =
      igniter.rewrite |> Rewrite.source!("lib/test/product.ex") |> Rewrite.Source.get(:content)

    [{product, _binary}] =
      Code.compile_string(
        String.replace(source, "Test.Product", "#{inspect(__MODULE__)}.#{name}")
      )

    product
  end

  defp no_framework_config(igniter) do
    for source <- Rewrite.sources(igniter.rewrite),
        String.starts_with?(Rewrite.Source.get(source, :path), "config/") do
      refute Rewrite.Source.get(source, :content) =~ "lagrange_"
    end

    true
  end

  @tag subject: "Mix.Tasks.LagrangeModelAccess.Install/copies-no-port-default"
  test "model access installs with its six port defaults left in the package" do
    assert no_framework_config(install(@no_section, "lagrange_model_access.install"))
  end

  @tag scenario: "platform/FR-074/S1"
  test "storage installs into a product without it, and the doctor passes" do
    igniter = install(@without_storage)

    assert_has_patch(igniter, "lib/test/product.ex", """
    + |    extension(Lagrange.Storage.Extension)
    """)

    assert no_framework_config(igniter)

    product = compiled(igniter, Installed)
    assert Lagrange.Storage.Extension in Enum.map(Info.extensions(product), & &1.module)

    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{product: product})

    assert [] =
             for(
               %{status: :fail} = failed <- Lagrange.Platform.Application.diagnose(),
               do: failed
             )
  end

  @tag scenario: "platform/FR-074/S2"
  test "a second install changes nothing" do
    for task <-
          ~w(lagrange_storage.install lagrange_billing.install lagrange_model_access.install) do
      @without_storage
      |> install(task)
      |> apply_igniter!()
      |> Igniter.compose_task(task, [])
      |> assert_unchanged()
    end
  end

  @tag subject:
         "Mix.Tasks.LagrangeStorage.Install/a-product-without-a-section-keeps-the-default-set"
  test "a product without a section gets the default set written out, storage among it" do
    igniter = install(@no_section)

    assert_has_patch(igniter, "lib/test/product.ex", """
    + |  extensions do
    + |    extension(Lagrange.Billing.Extension)
    + |    extension(Lagrange.ModelAccess.Extension)
    + |    extension(Lagrange.Storage.Extension)
    + |  end
    """)

    assert Enum.map(Info.extensions(compiled(igniter, Defaults)), & &1.module) ==
             Lagrange.Platform.Application.default_extensions()
  end
end
