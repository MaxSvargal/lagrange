defmodule Lagrange.Storage.Backend.GatewayFrameTest do
  use ExUnit.Case, async: true

  alias Lagrange.Storage.Backend.Gateway

  defmodule Transport do
    def socket(path), do: {:ok, path}
  end

  @tag scenario: "sandbox/FR-1559"
  test "a request frame names nothing of this node, so a gateway's VM decodes it safely" do
    path = Path.join(System.tmp_dir!(), "gwf-#{System.unique_integer([:positive])}.sock")
    on_exit(fn -> File.rm(path) end)

    {:ok, listen} =
      :gen_tcp.listen(0, [:binary, packet: 4, active: false, ifaddr: {:local, path}])

    parent = self()

    spawn_link(fn ->
      {:ok, socket} = :gen_tcp.accept(listen)
      {:ok, frame} = :gen_tcp.recv(socket, 0)
      send(parent, {:frame, frame})
      {tag, _request} = :erlang.binary_to_term(frame)
      :gen_tcp.send(socket, :erlang.term_to_binary({tag, {:ok, :seen}}))
    end)

    assert {:ok, :seen} = Gateway.call({Transport, path}, {:lstat, "/", ""})
    assert_receive {:frame, frame}
    refute node_bound?(:erlang.binary_to_term(frame))
  end

  defp node_bound?(term) when is_reference(term) or is_pid(term) or is_port(term), do: true
  defp node_bound?(term) when is_tuple(term), do: term |> Tuple.to_list() |> node_bound?()
  defp node_bound?(term) when is_list(term), do: Enum.any?(term, &node_bound?/1)
  defp node_bound?(term) when is_map(term), do: term |> Map.to_list() |> node_bound?()
  defp node_bound?(_term), do: false
end
