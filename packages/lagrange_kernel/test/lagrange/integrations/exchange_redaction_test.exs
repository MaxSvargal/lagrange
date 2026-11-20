defmodule Lagrange.Integrations.ExchangeRedactionTest do
  @moduledoc """
  `platform/FR-286/S1` and `platform/FR-288/S1`: the error a logged call
  returns and the line it logs carry no secret its log context names, and a
  product logs a call, masking its own sensitive key, with the log context
  alone.
  """
  # protects: no named secret in a logged call's error, log line or entry
  use Lagrange.Platform.DataCase, async: true

  import ExUnit.CaptureLog

  alias Lagrange.Integrations.ExchangeLogEntry
  alias Lagrange.Platform.TestSupport.Generators

  @token "tk-7741-secret"
  @marker "[REDACTED]"

  defmodule FixtureAdapter do
    @moduledoc false
    # A product adapter: its only logging code is the log context.
    def send_code(tenant_id, secret, pin, stub) do
      Lagrange.Http.request(
        :fixture_payments,
        [
          method: :post,
          url: "https://pay.example/confirm",
          json: %{"pin" => pin, "account" => "acme"},
          headers: [{"x-merchant-secret", secret}],
          plug: {Req.Test, stub}
        ],
        log: %{tenant_id: tenant_id, operation: :confirm, secrets: [secret], keys: ["pin"]}
      )
    end
  end

  setup do
    %{tenant: Generators.Tenancy.active_tenant()}
  end

  defp entries(tenant_id), do: Ash.read!(ExchangeLogEntry, tenant: tenant_id, authorize?: false)

  @tag scenario: "platform/FR-286/S1"
  test "an error carrying the credential is masked in what is returned and logged", ctx do
    # The stub echoes the Authorization header it was sent.
    Req.Test.stub(__MODULE__.Echo, fn conn ->
      [auth] = Plug.Conn.get_req_header(conn, "authorization")
      conn |> Plug.Conn.put_status(401) |> Req.Test.text("rejected: " <> auth)
    end)

    {result, log} =
      with_log(fn ->
        Lagrange.Http.request(
          :fixture_sms,
          [
            url: "https://sms.example/send",
            auth: {:bearer, @token},
            plug: {Req.Test, __MODULE__.Echo}
          ],
          log: %{tenant_id: ctx.tenant.id, operation: :deliver, secrets: [@token]}
        )
      end)

    assert {:error, %{kind: :unauthorized, status: 401} = error} = result
    inspected = inspect(error, limit: :infinity, printable_limit: :infinity)

    refute inspected =~ @token
    assert inspected =~ @marker
    refute log =~ @token
    assert log =~ @marker
  end

  @tag scenario: "platform/FR-288/S1"
  test "a fixture adapter logs by option, and the entry masks its key and its secret", ctx do
    test = self()

    Req.Test.stub(__MODULE__.Payments, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      send(test, {:sent, body, Plug.Conn.get_req_header(conn, "x-merchant-secret")})
      Req.Test.json(conn, %{"confirmed" => true})
    end)

    assert {:ok, %{status: 200}} =
             FixtureAdapter.send_code(ctx.tenant.id, "ms-5520-77", "4471", __MODULE__.Payments)

    assert_received {:sent, body, ["ms-5520-77"]}
    assert body =~ "4471"

    assert [entry] = entries(ctx.tenant.id)
    text = inspect(entry.request, limit: :infinity, printable_limit: :infinity)

    refute text =~ "ms-5520-77"
    refute text =~ "4471"
    assert Jason.decode!(entry.request["body"])["pin"] == @marker
    assert Jason.decode!(entry.request["body"])["account"] == "acme"
    assert text =~ @marker
  end
end
