defmodule Lagrange.Hosting.Web.ColdStartForwardTest do
  @moduledoc """
  A held request that is not a browser page is forwarded to the woken
  application and answered with its response, or gets `503` with
  `Retry-After` at its bound (`sandbox/FR-348`).
  """
  use Lagrange.Platform.DataCase, async: true
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  @moduletag :capture_log

  import LagrangeTestKit.Config, only: [with_config: 2]
  import Plug.Conn, only: [get_resp_header: 2, put_req_header: 3]
  import Plug.Test, only: [conn: 3]

  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Project
  alias Lagrange.Hosting.Routing.DomainRegistration
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Mechanism
  alias Lagrange.Hosting.Web.ColdStart
  alias Lagrange.Hosting.Workers.ColdStartWorker
  alias Lagrange.Platform.TestSupport.Generators.Tenancy

  @endpoint Lagrange.Hosting.Test.Endpoint
  @payload ~s({"id":"evt_1","amount":4200,"note":"café"})

  setup do
    ctx = %{
      stack: Mechanism.install(:healthy, stack: :recording),
      tenant: Tenancy.active_tenant()
    }

    Map.merge(ctx, sleeping(ctx))
  end

  @tag scenario: "sandbox/FR-348/S1"
  test "a webhook wakes the site and gets the application's own answer", ctx do
    with_config(:lagrange_hosting, [{ColdStart, hold_ms: 1_000, webhook_hold_ms: 10_000}])
    port = application(201, ~s({"received":true}))

    Task.start_link(fn ->
      Process.sleep(1_500)
      wake(ctx.record, port)
    end)

    conn =
      :post
      |> conn("http://#{ctx.hostname}/hooks/pay?source=psp", @payload)
      |> put_req_header("content-type", "application/json")
      |> put_req_header("x-signature", "sig-1")
      |> request()

    assert conn.status == 201
    assert conn.resp_body == ~s({"received":true})
    assert get_resp_header(conn, "location") == []
    assert get_resp_header(conn, "x-app") == ["stub"]

    assert_receive {:received, request}, 1_000
    assert request.line == "POST /hooks/pay?source=psp HTTP/1.1"
    assert request.body == @payload
    assert "x-signature: sig-1" in request.headers
    assert "content-type: application/json" in request.headers
  end

  @tag scenario: "sandbox/FR-348/S2"
  test "a webhook whose start outlasts the bound gets 503 with Retry-After", ctx do
    with_config(:lagrange_hosting, [{ColdStart, hold_ms: 100, webhook_hold_ms: 800}])

    {conn, elapsed} =
      timed(fn ->
        :post
        |> conn("http://#{ctx.hostname}/hooks/pay", @payload)
        |> put_req_header("content-type", "application/json")
        |> request()
      end)

    assert conn.status == 503
    assert [_seconds] = get_resp_header(conn, "retry-after")
    assert elapsed >= 800
    assert [%{args: %{"environment_id" => env}}] = all_enqueued(worker: ColdStartWorker)
    assert env == to_string(ctx.environment.id)
  end

  @tag scenario: "sandbox/FR-348/S2"
  test "a browser page is held only the page hold, then gets 503 with Retry-After", ctx do
    with_config(:lagrange_hosting, [{ColdStart, hold_ms: 300, webhook_hold_ms: 10_000}])

    {conn, elapsed} =
      timed(fn ->
        :post
        |> conn("http://#{ctx.hostname}/contact", "name=Ann")
        |> put_req_header("accept", "text/html,application/xhtml+xml")
        |> put_req_header("content-type", "application/x-www-form-urlencoded")
        |> request()
      end)

    assert conn.status == 503
    assert [_seconds] = get_resp_header(conn, "retry-after")
    assert elapsed in 300..5_000
  end

  @tag scenario: "sandbox/FR-348/S1"
  test "a webhook hold of zero keeps the redirect once the site runs", ctx do
    with_config(:lagrange_hosting, [{ColdStart, hold_ms: 5_000, webhook_hold_ms: 0}])
    port = application(201, "")

    Task.start_link(fn ->
      Process.sleep(500)
      wake(ctx.record, port)
    end)

    conn = request(conn(:post, "http://#{ctx.hostname}/hooks/pay", @payload))

    assert conn.status == 307
    assert get_resp_header(conn, "location") == ["/hooks/pay"]
    refute_received {:received, _request}
  end

  defp request(conn), do: @endpoint.call(conn, @endpoint.init([]))

  defp timed(fun) do
    started = System.monotonic_time(:millisecond)
    result = fun.()
    {result, System.monotonic_time(:millisecond) - started}
  end

  defp wake(record, port) do
    record
    |> Ash.update!(%{}, action: :mark_starting, authorize?: false)
    |> Ash.update!(%{address: "127.0.0.1:#{port}"}, action: :mark_running, authorize?: false)

    Mechanism.set_status(record, :running)
  end

  defp application(status, body) do
    test = self()
    {:ok, listen} = :gen_tcp.listen(0, [:binary, active: false, packet: :raw, reuseaddr: true])
    {:ok, port} = :inet.port(listen)

    Task.start_link(fn ->
      {:ok, socket} = :gen_tcp.accept(listen, 30_000)
      send(test, {:received, read_request(socket, "")})

      :ok =
        :gen_tcp.send(socket, [
          "HTTP/1.1 #{status} Answer\r\n",
          "x-app: stub\r\n",
          "content-type: application/json\r\n",
          "content-length: #{byte_size(body)}\r\n",
          "connection: close\r\n\r\n",
          body
        ])

      :gen_tcp.close(socket)
      :gen_tcp.close(listen)
    end)

    port
  end

  defp read_request(socket, buffer) do
    case :binary.split(buffer, "\r\n\r\n") do
      [head, rest] ->
        [line | headers] = String.split(head, "\r\n")
        headers = Enum.map(headers, &String.downcase(&1, :ascii))
        length = content_length(headers)
        %{line: line, headers: headers, body: read_body(socket, rest, length)}

      [_partial] ->
        {:ok, data} = :gen_tcp.recv(socket, 0, 5_000)
        read_request(socket, buffer <> data)
    end
  end

  defp content_length(headers) do
    Enum.find_value(headers, 0, fn
      "content-length: " <> value -> String.to_integer(value)
      _other -> nil
    end)
  end

  defp read_body(_socket, body, length) when byte_size(body) >= length, do: body

  defp read_body(socket, body, length) do
    {:ok, data} = :gen_tcp.recv(socket, 0, 5_000)
    read_body(socket, body <> data, length)
  end

  defp sleeping(%{stack: stack, tenant: tenant}) do
    project =
      Ash.create!(Project, %{owner_ref: tenant.id, name: "hooks"},
        action: :create,
        authorize?: false
      )

    environment =
      Ash.create!(
        Environment,
        %{
          project_id: project.id,
          name: "env-#{System.unique_integer([:positive])}",
          target_stack: :elixir,
          template_name: "elixir",
          idle_timeout_seconds: 300,
          network_allowlist: nil
        },
        action: :create,
        authorize?: false
      )

    suffix = 8 |> :crypto.strong_rand_bytes() |> Base.encode16(case: :lower)
    hostname = "hook-#{System.unique_integer([:positive])}-#{suffix}.example.com"

    Ash.create!(
      DomainRegistration,
      %{hostname: hostname, kind: :derived, environment_id: environment.id, tenant_id: tenant.id},
      action: :attach,
      authorize?: false
    )

    record =
      Ash.create!(
        SandboxRecord,
        %{
          id: Ash.UUID.generate(),
          owner_ref: tenant.id,
          template_ref: environment.template_name,
          environment_ref: to_string(environment.id),
          mechanism: stack
        },
        action: :provision,
        authorize?: false
      )

    Mechanism.set_status(record, :stopped)

    %{hostname: hostname, environment: environment, record: record}
  end
end
