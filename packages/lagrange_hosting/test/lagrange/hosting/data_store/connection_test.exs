defmodule Lagrange.Hosting.DataStore.ConnectionTest do
  @moduledoc "A data-store connection whose caller dies without closing it is closed."
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.DataStore.Connection

  defp opts do
    Lagrange.Platform.TestRepo.config()
    |> Keyword.take([:hostname, :port, :username, :password, :database, :socket_dir])
  end

  test "a caller killed before close takes its connection and the owner with it" do
    test = self()

    caller =
      spawn(fn ->
        {:ok, conn} = Connection.start_connection(opts())
        send(test, {:opened, conn, Process.get({Lagrange.Hosting.DataStore, :owner, conn})})
        receive do: (:never -> :ok)
      end)

    assert_receive {:opened, conn, owner}, 15_000
    watched = for pid <- [conn, owner], do: Process.monitor(pid)

    Process.exit(caller, :kill)

    for ref <- watched, do: assert_receive({:DOWN, ^ref, :process, _pid, _reason}, 5_000)
  end
end
