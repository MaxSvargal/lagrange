defmodule Axonn.Db.PreflightTaskTest do
  @moduledoc """
  `mix axonn.db.preflight` starts the compose service only when
  `:dev_compose` names a file (`platform/FR-047`); unset, it never calls `docker`.
  """
  use ExUnit.Case, async: true

  import AxonnTestKit.Config, only: [with_config: 2, without_config: 2]
  import AxonnTestKit.Env, only: [with_env: 1]

  alias Mix.Tasks.Axonn.Db.Preflight, as: Task

  defmodule ClosedRepo do
    def config, do: [hostname: "127.0.0.1", port: 1]
  end

  setup do
    with_config(:axonn_resource, repo: ClosedRepo)
    with_env(AXONN_DB_AUTOSTART: "1")
  end

  @tag subject: "Mix.Tasks.Axonn.Db.Preflight/unset-compose-never-calls-docker"
  test "with :dev_compose unset, an unreachable database is only reported" do
    without_config(:axonn_platform, [:dev_compose])

    error = assert_raise Mix.Error, fn -> Task.run([]) end

    assert error.message =~ "Nothing is accepting connections on 127.0.0.1:1"
    refute error.message =~ "docker"
  end

  @tag subject: "Mix.Tasks.Axonn.Db.Preflight/set-compose-names-it-in-the-fix"
  test "with :dev_compose set, the reported fix names that file" do
    with_config(:axonn_platform, dev_compose: "docker/not-here.yml")
    with_env(AXONN_DB_AUTOSTART: nil)

    error = assert_raise Mix.Error, fn -> Task.run([]) end

    assert error.message =~ "docker compose -f docker/not-here.yml up -d postgres"
  end
end
