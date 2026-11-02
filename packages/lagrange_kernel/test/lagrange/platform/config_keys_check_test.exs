defmodule Lagrange.Platform.ConfigKeysCheckTest do
  @moduledoc "The `config_keys` boot check over what a repo's `init/2` resolves (`platform/FR-052`)."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Platform.Application, as: PlatformApplication

  defmodule Repo do
    def config, do: [otp_app: :config_keys_check_app]
  end

  defp findings(pool_size) do
    with_config(:lagrange_kernel, repo: Repo)
    with_config(:config_keys_check_app, [{Repo, pool_size: pool_size}])

    for %{check: "config_keys", status: :fail, fix: fix} <- PlatformApplication.diagnose(),
        fix =~ "pool_size",
        do: fix
  end

  @tag subject: "platform/FR-052/a-repo-resolves-a-computed-pool-size"
  test "a pool size the repo computes at start is valid" do
    assert findings({Lagrange.TestKit.PoolSize, :size, []}) == []
  end

  @tag subject: "platform/FR-052/a-repo-resolves-a-computed-pool-size"
  test "a pool size the repo derives is valid" do
    assert findings(:derived) == []
  end

  @tag subject: "platform/FR-052/a-repo-resolves-a-computed-pool-size"
  test "any other pool size is refused" do
    assert [message] = findings("ten")
    assert message =~ "must be a positive integer"
    assert findings(10) == []
  end
end
