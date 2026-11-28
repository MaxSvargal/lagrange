defmodule Lagrange.TestKit.Journey.LiveViewsDownTest do
  @moduledoc "`verification/FR-062`: the runner waits for the LiveViews of a closed session to stop before the next act."
  use ExUnit.Case, async: true

  alias LagrangeWeb.Journey.Runner

  @tag subject: "LagrangeWeb.Journey.Runner/live-views-stop-before-the-next-act"
  test "a LiveView slow to terminate is gone when the wait returns" do
    owner = self()
    LagrangeTestKit.Owner.open(owner, "live-views-down")
    on_exit(fn -> LagrangeTestKit.Owner.close(owner) end)

    view =
      spawn(fn ->
        Process.flag(:trap_exit, true)
        Process.put(:"$process_label", {Phoenix.LiveView, __MODULE__, "lv:test"})
        Process.put(:"$callers", [owner])
        LagrangeTestKit.Owner.lookup()
        send(owner, :registered)

        receive do
          {:EXIT, _from, _reason} -> Process.sleep(200)
        end
      end)

    assert_receive :registered
    assert Runner.live_views() == [view]

    Process.exit(view, :shutdown)
    Runner.await_down([view])

    refute Process.alive?(view)
  end
end
