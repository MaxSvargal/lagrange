defmodule Lagrange.Hosting.SuiteHooksTest do
  @moduledoc "`testing/FR-922/S3`: the sandbox hooks come with the Hosting extension."
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.Extension
  alias Lagrange.Hosting.Suite.{DatabaseSweeper, SandboxReaper}

  @tag scenario: "testing/FR-922/S3"
  @tag subject: "Lagrange.Hosting.Extension.suite/0"
  test "Hosting names the reaper and the sweeper, each answering its call" do
    assert Extension.suite() == [reaper: SandboxReaper, sweeper: DatabaseSweeper]
    assert function_exported?(Code.ensure_loaded!(SandboxReaper), :reap_stale!, 0)
    assert function_exported?(Code.ensure_loaded!(DatabaseSweeper), :sweep, 0)
  end

  @tag scenario: "testing/FR-922/S3"
  @tag subject: "Lagrange.Hosting.Extension.suite/0/non-hosting-extension"
  test "an extension that is not Hosting has no such row" do
    refute function_exported?(Code.ensure_loaded!(Lagrange.Storage.Extension), :suite, 0)
  end
end
