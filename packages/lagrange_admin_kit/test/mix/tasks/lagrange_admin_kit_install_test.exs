defmodule Mix.Tasks.LagrangeAdminKit.InstallTest do
  @moduledoc "`mix lagrange_admin_kit.install` mounts the operator console once (`platform/FR-074`)."
  # Sync: node_global -- Igniter's project build disturbs the shared Mix and code state the async suites read.
  use ExUnit.Case, async: false

  import Igniter.Test

  @tag subject: "Mix.Tasks.LagrangeAdminKit.Install/mounts-the-console-once"
  test "writes the admin router, declaration, endpoint and config, then changes nothing" do
    igniter =
      test_project()
      |> Igniter.compose_task("lagrange_admin_kit.install", [])
      |> assert_creates("lib/test_admin_web/router.ex")
      |> assert_creates("lib/test_admin_web/admin.ex")
      |> assert_creates("lib/test_admin_web/endpoint.ex")
      |> assert_has_notice(&(&1 =~ "TestAdminWeb.Endpoint"))

    config =
      igniter.rewrite |> Rewrite.source!("config/config.exs") |> Rewrite.Source.get(:content)

    assert config =~ "config :lagrange_admin_kit, endpoint: TestAdminWeb.Endpoint"
    assert config =~ ~s(key: "_test_admin_key")
    assert config =~ "pubsub_server: Test.PubSub"

    endpoint =
      igniter.rewrite
      |> Rewrite.source!("lib/test_admin_web/endpoint.ex")
      |> Rewrite.Source.get(:content)

    assert endpoint =~ "studio: {:test, TestWeb.Endpoint}"

    igniter
    |> apply_igniter!()
    |> Igniter.compose_task("lagrange_admin_kit.install", [])
    |> assert_unchanged()
  end
end
