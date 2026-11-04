defmodule Lagrange.Platform.StandaloneMigrationsTest do
  @moduledoc "A product gets the standalone host's migrations only for its project (`testing/FR-920`)."
  # Sync: app_env -- `LagrangeTestKit.migration_paths/0` reads the node's application env.
  use ExUnit.Case, async: false

  import LagrangeTestKit.State, only: [global_config: 2]

  @key Lagrange.Assets.Asset
  @standalone Lagrange.Platform.Standalone

  @tag scenario: "testing/FR-920/S4"
  @tag subject: "testing/FR-920/S4/host-project-no-standalone"
  test "a product whose assets point at its own project gets none of them" do
    global_config(:lagrange_storage, [{@key, project_resource: MyProduct.Project}])

    refute @standalone.migrations_path() in LagrangeTestKit.migration_paths()
  end

  @tag scenario: "testing/FR-920/S4"
  @tag subject: "testing/FR-920/S4/standalone-project-keeps-them"
  test "a product whose assets point at the standalone project keeps them, named or by default" do
    global_config(:lagrange_storage, [
      {@key, project_resource: Lagrange.Platform.Standalone.Project}
    ])

    assert @standalone.migrations_path() in LagrangeTestKit.migration_paths()

    global_config(:lagrange_storage, [{@key, []}])

    assert @standalone.migrations_path() in LagrangeTestKit.migration_paths()
  end
end
