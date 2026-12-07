defmodule Lagrange.Hosting.ProbeLinksServedTest do
  @moduledoc "`platform/FR-106`: a publish's smoke asks for every stylesheet and script its page links."
  use ExUnit.Case, async: true

  alias Lagrange.Hosting.Probe

  @page """
  <!DOCTYPE html><html><head>
  <link rel="stylesheet" href="/assets/app.css" />
  <link rel="icon" href="/favicon.ico" />
  <link href="https://fonts.example/f.css" rel="stylesheet">
  <script defer type="text/javascript" src="/assets/js/app.js"></script>
  </head><body>hi</body></html>
  """

  @tag scenario: "platform/FR-106/S4"
  test "a page whose stylesheet and script are served passes" do
    address =
      stub(%{
        "/" => {200, @page},
        "/assets/app.css" => {200, "body{}"},
        "/assets/js/app.js" => {200, "1"}
      })

    assert :ok = Probe.links_served(address, "/")
  end

  @tag scenario: "platform/FR-106/S4"
  test "a linked stylesheet that answers 404 fails the smoke and is named" do
    address = stub(%{"/" => {200, @page}, "/assets/js/app.js" => {200, "1"}})

    assert {:error, {:route, said}} = Probe.links_served(address, "/")
    assert said == "/assets/app.css, which the page links, answered 404"
  end

  @tag scenario: "platform/FR-106/S4"
  test "an empty linked stylesheet fails the smoke" do
    address =
      stub(%{
        "/" => {200, @page},
        "/assets/app.css" => {200, ""},
        "/assets/js/app.js" => {200, "1"}
      })

    assert {:error, {:route, said}} = Probe.links_served(address, "/")
    assert said =~ "/assets/app.css, which the page links, is empty"
  end

  @tag scenario: "platform/FR-106/S4"
  test "a page behind a redirect on the same address is followed to its links" do
    address =
      stub(%{
        "/" => {302, "/sign-in"},
        "/sign-in" => {200, @page},
        "/assets/js/app.js" => {200, "1"}
      })

    assert {:error, {:route, said}} = Probe.links_served(address, "/")
    assert said =~ "/assets/app.css"
  end

  @tag scenario: "platform/FR-106/S4"
  test "a page that redirects to itself fails naming the loop" do
    address = stub(%{"/" => {302, "/"}})

    assert {:error, {:route, said}} = Probe.links_served(address, "/")
    assert said == "/ redirected more than 10 times"
  end

  @tag scenario: "sandbox/FR-319/S1/probe-links"
  test "a page and a link with letters outside ASCII are asked percent-encoded" do
    address =
      stub(%{
        "/%C3%A9" => {200, ~s(<script src="/assets/%C3%B1.js"></script>)},
        "/assets/%C3%B1.js" => {200, "1"}
      })

    assert :ok = Probe.links_served(address, "/é")
  end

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
        pid = spawn(fn -> respond(client, routes) end)
        :ok = :gen_tcp.controlling_process(client, pid)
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
      {head, body} =
        case Map.get(routes, path, {404, "not found"}) do
          {status, location} when status in 300..399 ->
            {"HTTP/1.1 #{status} X\r\nlocation: #{location}\r\n", ""}

          {status, body} ->
            {"HTTP/1.1 #{status} X\r\n", body}
        end

      :gen_tcp.send(
        client,
        head <> "content-length: #{byte_size(body)}\r\nconnection: close\r\n\r\n" <> body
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
end
