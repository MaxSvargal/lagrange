defmodule Mix.Tasks.Lagrange.CodegenTest do
  @moduledoc "`mix lagrange.codegen` runs `ash.codegen` per layer (`platform/FR-330`)."
  # Sync: node_global -- ash.codegen reruns the compile task and the test adds an app to the code path.
  use ExUnit.Case, async: false

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Mix.Tasks.Lagrange.Codegen

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule ShopRepo do
    def config, do: [otp_app: :fr330_shop]
  end

  @things ~S"""
  defmodule Mix.Tasks.Lagrange.CodegenTest.Thing do
    use Ash.Resource,
      domain: Mix.Tasks.Lagrange.CodegenTest.Things,
      data_layer: AshPostgres.DataLayer

    postgres do
      table "fr330_things"
      repo Lagrange.Platform.TestRepo
    end

    attributes do
      uuid_primary_key :id
    end
  end

  defmodule Mix.Tasks.Lagrange.CodegenTest.Things do
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      resource Mix.Tasks.Lagrange.CodegenTest.Thing
    end
  end
  """

  alias Mix.Tasks.Lagrange.CodegenTest.Things

  setup_all do
    {_modules, _diagnostics} = Code.with_diagnostics(fn -> Code.compile_string(@things) end)
    :ok
  end

  defmodule Stock do
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def ash_domains, do: [Mix.Tasks.Lagrange.CodegenTest.Things]

    @impl Lagrange.Extension
    def migrations_path, do: nil
  end

  defmodule Shop do
    use Lagrange.Product

    identity do
      name("Shop")
      currency(:usd)
    end

    extensions do
      extension(Mix.Tasks.Lagrange.CodegenTest.Stock)
    end
  end

  setup %{tmp_dir: dir} do
    shop = Path.join(dir, "fr330_shop")
    File.mkdir_p!(Path.join(shop, "ebin"))

    File.write!(
      Path.join(shop, "ebin/fr330_shop.app"),
      "{application, fr330_shop, [{env, [{ash_domains, []}]}]}.\n"
    )

    Code.prepend_path(Path.join(shop, "ebin"))
    :ok = Application.load(:fr330_shop)

    on_exit(fn ->
      Application.unload(:fr330_shop)
      Code.delete_path(Path.join(shop, "ebin"))
    end)

    with_config(:lagrange_kernel, product: Shop)
    LagrangeTestKit.Shell.capture()

    %{dir: dir, shop: shop, deps: Path.join(dir, "deps")}
  end

  defp codegen(layers, args),
    do: Codegen.run_layers(layers, args, fn argv -> Mix.Task.get!("ash.codegen").run(argv) end)

  defp kernel(ctx, source) do
    layers = Codegen.layers(ShopRepo, %{lagrange_kernel: source}, ctx.deps)
    assert [%{app: :lagrange_kernel} = kernel] = layers
    kernel
  end

  defp files(dir), do: dir |> Path.join("**/*") |> Path.wildcard() |> Enum.sort()

  @tag subject: "platform/FR-330/S1"
  test "an extension with no migrations lands in the product layer", ctx do
    layers = Codegen.layers(ShopRepo, %{fr330_shop: ctx.shop}, ctx.deps)
    assert [%{app: :fr330_shop, check?: false} = shop] = layers
    assert shop.domains == [Things]

    codegen([shop], ["add_thing"])

    [migration] = Path.wildcard(Path.join(ctx.shop, "priv/repo/migrations/*_add_thing.exs"))
    assert File.read!(migration) =~ "create table(:fr330_things"

    assert [_snapshot] =
             Path.wildcard(Path.join(ctx.shop, "priv/resource_snapshots/**/fr330_things/*.json"))
  end

  @tag subject: "platform/FR-330/S2"
  test "a fetched layer is checked, not written", ctx do
    source = Path.join(ctx.deps, "lagrange/packages/lagrange_kernel")
    File.mkdir_p!(Path.join(source, "priv/repo/migrations"))
    before = files(ctx.deps)

    layer = kernel(ctx, source)
    assert layer.check?

    codegen([layer], [])

    assert files(ctx.deps) == before
    assert_received {:mix_shell, :error, [report]}
    assert report =~ "lagrange_kernel has pending migrations"
  end

  @tag subject: "platform/FR-330/S3"
  test "a checkout under the variable is written", ctx do
    source = Path.join(ctx.dir, "clone/packages/lagrange_kernel")
    layer = kernel(ctx, source)
    refute layer.check?

    codegen([layer], ["grow_kernel"])

    assert [_ | _] = Path.wildcard(Path.join(source, "priv/repo/migrations/*_grow_kernel.exs"))
  end
end
