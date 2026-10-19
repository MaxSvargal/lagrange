# Promoted from openspec/changes/give-tests-their-context-by-declaration/contract/per_process_config_test.exs.
# A scenario test stops running the day its change is archived.

defmodule Axonn.Promoted.GiveTestsTheirContextByDeclaration.PerProcessConfigTest do
  @moduledoc "`testing/FR-025` -- configuration is overridden per test, not per node."
  use ExUnit.Case, async: true

  import Axonn.TestKit.Config, only: [with_config: 2]

  @key Axonn.Promoted.GiveTestsTheirContextByDeclaration.Key

  @tag subject: "Axonn.Config.get_env/3/process-test-did-not-start-reads-config"
  test "a process the test did not start reads the application config" do
    with_config(:axonn, [{@key, :mine}])
    parent = self()
    spawn(fn -> send(parent, {:read, Axonn.Config.get_env(:axonn, @key, :unset)}) end)

    assert_receive {:read, :unset}
  end
end
