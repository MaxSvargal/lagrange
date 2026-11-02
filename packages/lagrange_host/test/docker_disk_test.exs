defmodule LagrangeHost.DockerDiskTest do
  use ExUnit.Case, async: true

  alias LagrangeHost.DockerDisk

  defp free_port do
    {:ok, socket} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
    {:ok, port} = :inet.port(socket)
    :gen_tcp.close(socket)
    port
  end

  @tag subject: "testing/FR-935/S1"
  test "testing/FR-935/S1 -- a second caller waits until the first is out" do
    port = free_port()
    test = self()

    first =
      Task.async(fn ->
        DockerDisk.one_at_a_time(
          fn ->
            send(test, :first_in)

            receive do
              :leave -> :ok
            end
          end,
          port
        )
      end)

    assert_receive :first_in

    second =
      Task.async(fn -> DockerDisk.one_at_a_time(fn -> send(test, :second_in) end, port) end)

    refute_receive :second_in, 1_200
    send(first.pid, :leave)
    Task.await(first)
    assert_receive :second_in, 3_000
    Task.await(second)
  end

  @tag subject: "testing/FR-935/S1"
  test "testing/FR-935/S1 -- a caller that raises frees the lock" do
    port = free_port()

    assert_raise RuntimeError, fn ->
      DockerDisk.one_at_a_time(fn -> raise "boom" end, port)
    end

    assert DockerDisk.one_at_a_time(fn -> :in end, port) == :in
  end
end
