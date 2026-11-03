defmodule Lagrange.Hosting.Routing.ReconcilerStatusTest do
  @moduledoc """
  `CaddyReconciler.status/1` names the last pass and since when passes have
  been failing (`routing/FR-061`).
  """
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.Routing.CaddyReconciler

  defmodule SwitchSource do
    @moduledoc false

    def routes do
      if :persistent_term.get({__MODULE__, :failing}, true),
        do: raise(RuntimeError, "connection not available"),
        else: []
    end
  end

  defp failing(failing?), do: :persistent_term.put({SwitchSource, :failing}, failing?)

  setup do
    on_exit(fn -> :persistent_term.erase({SwitchSource, :failing}) end)
    failing(true)
    socket = start_empty_admin()

    name = :"reconciler_status_#{System.unique_integer([:positive])}"

    start_supervised!(
      {CaddyReconciler,
       name: name,
       source: SwitchSource,
       interval: :timer.hours(1),
       client_opts: [admin_socket: socket]}
    )

    {:error, _first} = CaddyReconciler.reconcile(name)
    %{name: name}
  end

  @tag scenario: "routing/FR-061/S1"
  test "failures keep the time they began", %{name: name} do
    %{last: %{at: first_at}, failing_since: since} = CaddyReconciler.status(name)
    assert DateTime.compare(since, first_at) in [:lt, :eq]

    {:error, _second} = CaddyReconciler.reconcile(name)

    assert %{
             last: %{result: {:error, {:route_source_failed, SwitchSource, _}}, at: second_at},
             failing_since: ^since
           } =
             CaddyReconciler.status(name)

    assert DateTime.compare(second_at, first_at) in [:gt, :eq]
  end

  @tag scenario: "routing/FR-061/S2"
  test "a pass that succeeds ends the run of failures", %{name: name} do
    failing(false)

    assert {:ok, 0} = CaddyReconciler.reconcile(name)
    assert %{last: %{result: {:ok, 0}}, failing_since: nil} = CaddyReconciler.status(name)
  end

  @tag scenario: "routing/FR-061/S3"
  test "no reconciler on the node" do
    assert CaddyReconciler.status(:"reconciler_absent_#{System.unique_integer([:positive])}") ==
             :no_router
  end

  defp start_empty_admin do
    path = Path.join("/tmp", "axs-#{System.unique_integer([:positive])}.sock")
    File.rm(path)

    {:ok, listen} =
      :gen_tcp.listen(0, [{:ifaddr, {:local, path}}, :binary, active: false, reuseaddr: true])

    server = spawn(fn -> serve_empty(listen) end)

    on_exit(fn ->
      Process.exit(server, :kill)
      File.rm(path)
    end)

    path
  end

  defp serve_empty(listen) do
    with {:ok, socket} <- :gen_tcp.accept(listen) do
      {:ok, _request} = :gen_tcp.recv(socket, 0, 5_000)

      :gen_tcp.send(
        socket,
        "HTTP/1.1 200 OK\r\ncontent-type: application/json\r\ncontent-length: 2\r\nconnection: close\r\n\r\n{}"
      )

      :gen_tcp.close(socket)
      serve_empty(listen)
    end
  end
end
