defmodule Lagrange.Engine.StartPlatformTest do
  @moduledoc "A product's suite starts through one call (`testing/FR-920`)."
  # Sync: app_env -- `Suite.prepare/2` writes the application's config
  use Lagrange.Engine.Test.DataCase, async: false

  alias Lagrange.Platform.Suite
  alias Lagrange.Platform.Test.FixtureProduct

  @starter Path.expand("../../../../lagrange_kernel/priv/templates/starter", __DIR__)

  defmodule OwnGlue do
    @moduledoc false
  end

  describe "testing/FR-920/S1" do
    @describetag scenario: "testing/FR-920/S1"
    @describetag given: [:tenant, scope: :platform_admin]

    @tag subject: "testing/FR-920/S1/helper-holds-one-call"
    test "a pipeline runs with no framework key in the suite's config", %{scope: scope} do
      assert @starter |> Path.join("test/test_helper.exs") |> File.read!() |> String.trim() ==
               "LagrangeTestKit.start_platform(product: MyApp.Product)"

      assert Keyword.keys(Config.Reader.read!(Path.join(@starter, "config/test.exs"), env: :test)) ==
               [:logger]

      held =
        Config.Reader.read!(Path.expand("../../../config/test_with_platform.exs", __DIR__),
          env: :test
        )

      for {key, value} <-
            Lagrange.Engine.Kernel.suite()[:config] |> Enum.map(&Tuple.delete_at(&1, 0)),
          row <- value do
        refute row in Keyword.get(held[:lagrange_engine], key, []), inspect({key, row})
      end

      report = Lagrange.Engine.Test.run(Lagrange.Engine.Test.Flows.Queued, %{}, scope: scope)

      assert report.run.state == :completed
    end
  end

  describe "testing/FR-920/S2" do
    @describetag scenario: "testing/FR-920/S2"

    setup do
      held = {
        Application.get_env(:lagrange_engine, Lagrange.Engine.Test),
        Application.get_env(:lagrange_kernel, Suite)
      }

      on_exit(fn ->
        {glue, suite} = held

        Application.put_all_env(
          lagrange_engine: [{Lagrange.Engine.Test, glue}],
          lagrange_kernel: [{Suite, suite}]
        )
      end)
    end

    @tag subject: "testing/FR-920/S2/suite-passes-its-glue"
    test "a suite's own glue is the one the engine's tests use" do
      Suite.prepare(FixtureProduct,
        config: [{:lagrange_engine, Lagrange.Engine.Test, [glue: OwnGlue]}],
        migrations: [],
        deps: nil
      )

      assert Lagrange.Engine.Test.Glue.impl() == OwnGlue
    end
  end
end
