defmodule Lagrange.Db.PreflightTaskTest do
  @moduledoc """
  `mix lagrange.db.preflight` starts the compose service only when
  `:dev_compose` names a file (`platform/FR-047`); unset, it never calls `docker`.
  """
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2, without_config: 2]
  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Mix.Tasks.Lagrange.Db.Preflight, as: Task

  defmodule ClosedRepo do
    def config, do: [hostname: "127.0.0.1", port: 1]
  end

  setup do
    with_config(:lagrange_resource, repo: ClosedRepo)
    with_env(LAGRANGE_DB_AUTOSTART: "1", AXONN_DB_AUTOSTART: nil)
  end

  @tag subject: "Mix.Tasks.Lagrange.Db.Preflight/unset-compose-never-calls-docker"
  test "with :dev_compose unset, an unreachable database is only reported" do
    without_config(:lagrange_kernel, [:dev_compose])

    error = assert_raise Mix.Error, fn -> Task.run([]) end

    assert error.message =~ "Nothing is accepting connections on 127.0.0.1:1"
    refute error.message =~ "docker"
  end

  @tag subject: "Mix.Tasks.Lagrange.Db.Preflight/set-compose-names-it-in-the-fix"
  test "with :dev_compose set, the reported fix names that file" do
    with_config(:lagrange_kernel, dev_compose: "docker/not-here.yml")
    with_env(LAGRANGE_DB_AUTOSTART: nil, AXONN_DB_AUTOSTART: nil)

    error = assert_raise Mix.Error, fn -> Task.run([]) end

    assert error.message =~ "docker compose -f docker/not-here.yml up -d postgres"
  end

  @tag subject: "Mix.Tasks.Lagrange.Db.Preflight/old-autostart-name-still-read"
  test "the old autostart variable is read and names the new one" do
    without_config(:lagrange_kernel, [:dev_compose])
    with_env(LAGRANGE_DB_AUTOSTART: nil, AXONN_DB_AUTOSTART: "1")

    ExUnit.CaptureIO.capture_io(fn ->
      error = assert_raise Mix.Error, fn -> Task.run([]) end
      assert error.message =~ "Nothing is accepting connections"
    end)
    |> then(&assert &1 =~ "use LAGRANGE_DB_AUTOSTART")
  end
end
