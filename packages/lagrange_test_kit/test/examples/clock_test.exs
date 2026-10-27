defmodule KitTest.Examples.ClockTest do
  use KitTest.Case, async: true

  defmodule QuietMailer do
    @behaviour KitTest.Mailer
    @impl true
    def deliver(_message), do: :ok
  end

  setup do
    stub_port(:mailer, QuietMailer)
    :ok
  end

  test "freeze stops the product's clock for this test" do
    at = freeze(~U[2026-03-01 08:00:00Z])

    assert KitTest.now() == at
    assert Task.async(&KitTest.now/0) |> Task.await() == at
  end

  test "advance moves the frozen clock without waiting" do
    freeze(~U[2026-03-01 08:00:00Z])
    {:sent, first} = KitTest.send_digest(nil)

    advance(:timer.hours(23))
    assert {:skipped, ^first} = KitTest.send_digest(first)

    advance(:timer.hours(1))
    assert {:sent, ~U[2026-03-02 08:00:00Z]} = KitTest.send_digest(first)
  end
end
