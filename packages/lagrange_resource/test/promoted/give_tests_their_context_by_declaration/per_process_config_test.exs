defmodule Lagrange.Promoted.GiveTestsTheirContextByDeclaration.PerProcessConfigTest do
  @moduledoc "`testing/FR-025` -- configuration is overridden per test, not per node."
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  @key Axonn.Promoted.GiveTestsTheirContextByDeclaration.Key

  @tag scenario: "testing/FR-025/S1"
  @tag subject: "testing/FR-025/S1/async-test-0-reads-its-own-value"
  test "async test 0 reads its own value from a task it started" do
    with_config(:axonn, [{@key, 0}])
    Enum.each(1..:rand.uniform(5), fn _ -> :erlang.yield() end)

    assert Task.async(fn -> Lagrange.Config.get_env(:axonn, @key) end) |> Task.await() == 0
  end

  for value <- 1..8 do
    @tag subject: "LagrangeTestKit.Config.with_config/2/async-test-#{value}-reads-its-own-value"
    test "async test #{value} reads its own value from a task it started" do
      with_config(:axonn, [{@key, unquote(value)}])
      Enum.each(1..:rand.uniform(5), fn _ -> :erlang.yield() end)

      assert Task.async(fn -> Lagrange.Config.get_env(:axonn, @key) end) |> Task.await() ==
               unquote(value)

      assert Lagrange.Config.fetch_env!(:axonn, @key) == unquote(value)
    end
  end

  @tag subject: "Lagrange.Config.get_env/3/process-test-did-not-start-reads-config"
  test "a process the test did not start reads the application config" do
    with_config(:axonn, [{@key, :mine}])
    parent = self()
    spawn(fn -> send(parent, {:read, Lagrange.Config.get_env(:axonn, @key, :unset)}) end)

    assert_receive {:read, :unset}
  end

  @tag scenario: "testing/FR-025/S2"
  @tag subject: "testing/FR-025/S2/compiled-for-prod-the-readers-contain-no"
  test "compiled for :prod, the readers contain no override lookup" do
    source = File.read!(Path.expand("../../../lib/lagrange/config.ex", __DIR__))

    prod = String.replace(source, "defmodule Lagrange.Config do", "defmodule Contract.ProdConfig do")
    test_env = Mix.env()

    [{module, beam}] =
      try do
        Mix.env(:prod)
        Code.compile_string(prod)
      after
        Mix.env(test_env)
      end

    {:ok, {_, [imports: imports]}} = :beam_lib.chunks(beam, [:imports])
    refute {:erlang, :process_info, 2} in imports
    refute {Process, :info, 2} in imports

    with_config(:axonn, [{@key, :overridden}])
    assert module.get_env(:axonn, @key, :environment) == :environment
  end
end

defmodule Lagrange.Promoted.GiveTestsTheirContextByDeclaration.SyncConfigTest do
  @moduledoc "`testing/FR-025/S3` -- a sync test's value reaches the processes the application started."
  # Sync: node_global -- the value must reach processes the test did not start
  use ExUnit.Case, async: false

  import LagrangeTestKit.Config, only: [with_config: 2]

  @key Axonn.Promoted.GiveTestsTheirContextByDeclaration.SyncKey

  @tag scenario: "testing/FR-025/S3"
  @tag subject: "testing/FR-025/S3/a-process-the-test-did-not-start"
  test "a process the test did not start reads the sync test's value" do
    with_config(:axonn, [{@key, :mine}])
    parent = self()
    spawn(fn -> send(parent, {:read, Lagrange.Config.get_env(:axonn, @key, :unset)}) end)

    assert_receive {:read, :mine}
  end
end
