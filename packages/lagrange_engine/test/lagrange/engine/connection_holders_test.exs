defmodule Lagrange.Engine.ConnectionHoldersTest do
  @moduledoc "The stage runner names itself to the pool (`deployment/FR-030`)."
  use ExUnit.Case, async: true

  alias Lagrange.Engine.StageRunner
  alias Lagrange.Platform.Repo.PoolSize

  @tag subject: "Lagrange.Platform.Repo.PoolSize.default/1/counts-a-package-s-connection-holders"
  test "the pool counts the runner's slots with no marker in any config" do
    refute Lagrange.Engine.Config.of(StageRunner)[:holds_connections?]

    assert PoolSize.default(otp_app: :pool_size_test_app, schedulers: 1, queues: []) ==
             2 + StageRunner.config(:concurrency)
  end
end
