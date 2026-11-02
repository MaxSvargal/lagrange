defmodule Lagrange.Hosting.SuiteHooksTest do
  @moduledoc "`testing/FR-922/S3`: the sandbox hooks come with the Hosting extension."
  # Sync: prepare/2 writes the suite's application env
  use ExUnit.Case, async: false

  alias Lagrange.Hosting.Extension
  alias Lagrange.Hosting.Suite.{DatabaseSweeper, SandboxReaper}
  alias Lagrange.Platform.Suite

  defmodule WithHosting do
    @moduledoc false
    use Lagrange.Product

    identity do
      name("With")
      theme(:with)
      currency(:usd)
    end

    extensions do
      extension(Lagrange.Hosting.Extension)
    end
  end

  defmodule WithoutHosting do
    @moduledoc false
    use Lagrange.Product

    identity do
      name("Without")
      theme(:without)
      currency(:usd)
    end
  end

  setup do
    suite = Application.get_env(:lagrange_kernel, Suite)
    on_exit(fn -> Application.put_all_env(lagrange_kernel: [{Suite, suite}]) end)
  end

  @tag scenario: "testing/FR-922/S3"
  @tag subject: "testing/FR-922/S3/hosting-names-both-hooks"
  test "Hosting names the reaper and the sweeper, each answering its call" do
    assert Extension.suite() == [reaper: SandboxReaper, sweeper: DatabaseSweeper]
    assert function_exported?(Code.ensure_loaded!(SandboxReaper), :reap_stale!, 0)
    assert function_exported?(Code.ensure_loaded!(DatabaseSweeper), :sweep, 0)
  end

  defmodule OrderSweeper do
    @moduledoc false
    def sweep, do: send(self(), :swept)
  end

  @tag scenario: "testing/FR-922/S3"
  @tag subject: "testing/FR-922/S3/sweeps-after-the-callers-after"
  test "the sweep runs after the caller's `after`, which configures what it reaches" do
    prepared =
      Suite.prepare(WithHosting,
        app: :lagrange_hosting,
        sweeper: OrderSweeper,
        migrations: [],
        deps: nil,
        after: fn -> send(self(), :caller_after) end
      )

    prepared[:after].()

    assert {:messages, [:caller_after, :swept]} = Process.info(self(), :messages)
  end

  @tag scenario: "testing/FR-922/S3"
  @tag subject: "testing/FR-922/S3/non-hosting-extension"
  test "an extension that is not Hosting has no such row" do
    assert Keyword.take(Lagrange.Storage.Extension.suite(), [:reaper, :sweeper]) == []
  end

  @tag scenario: "testing/FR-922/S3"
  @tag subject: "testing/FR-922/S3/hooks-follow-the-registered-extension"
  test "only a product that registers Hosting runs the reaper and the sweeper" do
    with_hosting = Suite.prepare(WithHosting, migrations: [], deps: nil)
    without_hosting = Suite.prepare(WithoutHosting, migrations: [], deps: nil)

    assert {with_hosting[:reaper], with_hosting[:sweeper]} == {SandboxReaper, DatabaseSweeper}
    assert {without_hosting[:reaper], without_hosting[:sweeper]} == {nil, nil}
  end
end
