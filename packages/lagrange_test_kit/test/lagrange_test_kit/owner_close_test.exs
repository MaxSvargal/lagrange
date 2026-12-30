defmodule LagrangeTestKit.OwnerCloseTest do
  @moduledoc "What the end of a test waits for: the processes it started, and nothing else."
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias LagrangeTestKit.Owner

  @tag subject: "LagrangeTestKit.Owner/close-waits-for-nothing-when-nothing-runs"
  test "an owner that started nothing closes at once" do
    owner = owner!()

    closes =
      for _ <- 1..50 do
        :ok = Owner.open(owner, "a test")
        {micros, :ok} = :timer.tc(fn -> Owner.close(owner) end)
        micros
      end

    # A close that waits takes its whole 20 ms grace, so the fastest one shows it on a loaded host too.
    assert Enum.min(closes) < 20_000
  end

  @tag subject: "LagrangeTestKit.Owner/close-lets-a-process-end-and-stops-the-rest"
  test "processes that end by themselves are let go, one that does not is stopped" do
    owner = owner!()
    :ok = Owner.open(owner, "a test")
    ending = for ms <- [1, 2, 5], do: member!(owner, ms)
    {:ok, staying} = Agent.start(fn -> Process.put(:"$callers", [owner]) end)

    log = capture_log(fn -> :ok = Owner.close(owner) end)

    refute Enum.any?([staying | ending], &Process.alive?/1)
    assert log =~ "#{inspect(staying)} was still running when a test ended"
    for pid <- ending, do: refute(log =~ inspect(pid))
  end

  defp owner!, do: start_supervised!({Agent, fn -> nil end}, id: make_ref())

  # A process that has the test among its callers, as one the test started has; it ends after `ms`.
  defp member!(owner, ms) do
    test = self()

    pid =
      spawn(fn ->
        Process.put(:"$callers", [owner])
        send(test, {:up, self()})

        receive do
          :never -> :ok
        after
          ms -> :ok
        end
      end)

    assert_receive {:up, ^pid}
    pid
  end
end
