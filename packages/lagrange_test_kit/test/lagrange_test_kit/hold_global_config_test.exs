defmodule LagrangeTestKit.HoldGlobalConfigTest do
  @moduledoc "`LagrangeTestKit.State.hold_global_config/0` undoes what a serial test's call wrote."
  use ExUnit.Case, async: false

  alias LagrangeTestKit.State

  @app :logger
  @kept :hold_global_config_kept
  @added :hold_global_config_added
  @removed :hold_global_config_removed

  setup do
    Application.put_env(@app, @kept, :held)
    Application.put_env(@app, @removed, :held)
    Application.delete_env(@app, @added)

    on_exit(fn ->
      assert Application.fetch_env(@app, @kept) == {:ok, :held}
      assert Application.fetch_env(@app, @removed) == {:ok, :held}
      assert Application.fetch_env(@app, @added) == :error
      Enum.each([@kept, @removed], &Application.delete_env(@app, &1))
    end)

    State.hold_global_config()
  end

  @tag subject: "LagrangeTestKit.State.hold_global_config/0/undoes-what-the-call-wrote"
  test "at exit a changed value is back, an added key is gone, a removed key is back" do
    Application.put_env(@app, @kept, :changed)
    Application.put_env(@app, @added, nil)
    Application.delete_env(@app, @removed)
  end
end

defmodule LagrangeTestKit.HoldGlobalConfigAsyncTest do
  @moduledoc false
  use ExUnit.Case, async: true

  @tag subject: "LagrangeTestKit.State.hold_global_config/0/refuses-an-async-module"
  test "an async module is refused" do
    assert_raise ArgumentError, ~r/async: false/, &LagrangeTestKit.State.hold_global_config/0
  end
end
