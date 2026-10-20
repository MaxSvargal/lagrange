defmodule KitTest.Examples.PortsTest do
  use ExUnit.Case, async: true
  import Axonn.TestKit.Ports
  import Axonn.TestKit.Clock

  defmodule QuietMailer do
    @behaviour KitTest.Mailer
    @impl true
    def deliver(_message), do: :ok
  end

  test "stub_port binds a fake for this test and the processes it starts" do
    stub_port(:mailer, QuietMailer)

    assert {:sent, _at} = Task.async(fn -> KitTest.send_digest(nil) end) |> Task.await()
  end

  test "expect_port counts the calls and checks them when the test ends" do
    test = self()
    expect_port(:mailer, fn message -> send(test, {:delivered, message}) && :ok end, 1)
    at = freeze(~U[2026-03-01 08:00:00Z])

    assert {:sent, ^at} = KitTest.send_digest(nil)
    assert_received {:delivered, %{subject: "digest", at: ^at}}
  end
end
