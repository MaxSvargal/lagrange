defmodule Lagrange.Hosting.Promoted.ProofAsksOnlyTheSandbox.ProofRedirectTest do
  @moduledoc """
  Promoted out of the archived change proof-asks-only-the-sandbox.

  `agents/FR-377` -- the serve step and the publish smoke ask the sandbox's own
  address only, and a redirect that leaves it is an answer.

  A listener on its own loopback port counts the connections it accepts, so
  "never sent" is read off the listener and not inferred from a status.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.Probe

  @deadline 3_000

  describe "agents/FR-377/S1" do
    @tag subject: "Lagrange.Hosting.Probe/redirect-to-loopback-is-not"
    test "a redirect to loopback is not followed and the route is answered" do
      {target, hits} = counting_listener()
      address = stub(%{"/" => {302, "http://#{target}/"}})

      assert :ok = Probe.serves(address, ["/"], accept: &(&1 < 500), deadline: @deadline)
      assert hits.() == 0
    end

    @tag subject: "Lagrange.Hosting.Probe/smoke-default-acceptance-does-not"
    test "the smoke's default acceptance does not follow it either" do
      {target, hits} = counting_listener()
      address = stub(%{"/" => {301, "http://#{target}/health"}})

      assert :ok = Probe.serves(address, ["/"], deadline: @deadline)
      assert hits.() == 0
    end
  end

  describe "agents/FR-377/S2" do
    @tag subject: "Lagrange.Hosting.Probe/same-address-redirect-to-500"
    test "a same-address redirect to a 500 fails naming the route and the status" do
      address = stub(%{"/" => {302, "/home"}, "/home" => {500, nil}})

      assert {:error, {:route, said}} =
               Probe.serves(address, ["/"], accept: &(&1 < 500), deadline: @deadline)

      assert said =~ "/"
      assert said =~ "500"
    end

    @tag subject: "Lagrange.Hosting.Probe/same-address-redirect-to-200"
    test "a same-address redirect to a 200 passes" do
      address = stub(%{"/" => {302, "/home"}, "/home" => {200, nil}})

      assert :ok = Probe.serves(address, ["/"], deadline: @deadline)
    end
  end

  describe "agents/FR-377/S3" do
    @tag subject: "Lagrange.Hosting.Probe/redirect-loop-fails-naming-route"
    test "a redirect loop fails naming the route and the bound" do
      address = stub(%{"/a" => {302, "/b"}, "/b" => {302, "/a"}})

      assert {:error, {:route, said}} =
               Probe.serves(address, ["/a"], accept: &(&1 < 500), deadline: @deadline)

      assert said =~ "/a"
      assert said =~ "redirected more than"
    end
  end

  describe "agents/FR-377/S4" do
    @tag subject: "Lagrange.Hosting.Probe/root-that-redirects-to-unreachable"
    test "a root that redirects to an unreachable address is smoked as served" do
      dead = unreachable_address()
      address = stub(%{"/" => {302, "http://#{dead}/"}})

      assert :ok = Probe.serves(address, ["/"], deadline: @deadline)
    end

    @tag subject: "Lagrange.Hosting.Probe/root-that-redirects-to-listener"
    test "a root that redirects to a listener leaves the listener unasked" do
      {target, hits} = counting_listener()
      address = stub(%{"/" => {307, "http://#{target}/"}})

      assert :ok = Probe.serves(address, ["/"], [])
      assert hits.() == 0
    end
  end

  # An address that answers each path from `routes`: `{status, location | nil}`.
  defp stub(routes) do
    {:ok, listen} = :gen_tcp.listen(0, [:binary, active: false, ip: {127, 0, 0, 1}, backlog: 64])
    {:ok, port} = :inet.port(listen)
    server = spawn(fn -> accept(listen, routes) end)
    :ok = :gen_tcp.controlling_process(listen, server)
    on_exit(fn -> Process.exit(server, :kill) end)
    "127.0.0.1:#{port}"
  end

  defp accept(listen, routes) do
    case :gen_tcp.accept(listen) do
      {:ok, client} ->
        pid =
          spawn(fn ->
            receive do
              :owned -> respond(client, routes)
            end
          end)

        :ok = :gen_tcp.controlling_process(client, pid)
        send(pid, :owned)
        accept(listen, routes)

      {:error, _closed} ->
        :ok
    end
  end

  defp respond(client, routes) do
    :ok = :inet.setopts(client, packet: :http_bin)

    with {:ok, {:http_request, _method, {:abs_path, path}, _version}} <-
           :gen_tcp.recv(client, 0, 5_000),
         :ok <- drain(client) do
      {status, location} = Map.get(routes, path, {404, nil})
      head = if location, do: "location: #{location}\r\n", else: ""

      :gen_tcp.send(
        client,
        "HTTP/1.1 #{status} X\r\n#{head}content-length: 0\r\nconnection: close\r\n\r\n"
      )
    end

    :gen_tcp.close(client)
  end

  defp drain(client) do
    case :gen_tcp.recv(client, 0, 5_000) do
      {:ok, {:http_header, _, _, _, _}} -> drain(client)
      {:ok, :http_eoh} -> :ok
      other -> other
    end
  end

  # A listener that accepts and counts connections; it never answers.
  defp counting_listener do
    {:ok, counter} = Agent.start_link(fn -> 0 end)
    {:ok, listen} = :gen_tcp.listen(0, [:binary, active: false, ip: {127, 0, 0, 1}, backlog: 64])
    {:ok, port} = :inet.port(listen)
    server = spawn(fn -> count(listen, counter) end)
    :ok = :gen_tcp.controlling_process(listen, server)
    on_exit(fn -> Process.exit(server, :kill) end)

    {"127.0.0.1:#{port}",
     fn ->
       receive do
       after
         100 -> :ok
       end

       Agent.get(counter, & &1)
     end}
  end

  defp count(listen, counter) do
    case :gen_tcp.accept(listen) do
      {:ok, client} ->
        Agent.update(counter, &(&1 + 1))
        :gen_tcp.close(client)
        count(listen, counter)

      {:error, _closed} ->
        :ok
    end
  end

  defp unreachable_address do
    {:ok, listen} = :gen_tcp.listen(0, [:binary, ip: {127, 0, 0, 1}])
    {:ok, port} = :inet.port(listen)
    :gen_tcp.close(listen)
    "127.0.0.1:#{port}"
  end
end
