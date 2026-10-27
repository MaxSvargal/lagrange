defmodule KitTest.Examples.EventsTest do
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

  test "assert_event waits on the event the code emits, matching its metadata" do
    at = freeze(~U[2026-03-01 08:00:00Z])
    listen([:kit_test, :digest, :sent])

    Task.start(fn -> KitTest.send_digest(nil) end)

    assert_event([:kit_test, :digest, :sent], %{at: ^at})
  end

  test "refute_event checks the event did not come" do
    at = freeze(~U[2026-03-01 08:00:00Z])
    listen([:kit_test, :digest, :sent])

    KitTest.send_digest(at)

    refute_event([:kit_test, :digest, :sent], %{at: ^at})
  end
end
