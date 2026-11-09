defmodule LagrangeWeb.Api.Idempotency do
  @moduledoc """
  `Idempotency-Key` on a v1 mutation (`api/FR-003`). The first request
  with a key runs and its answer is kept; the same key with the same
  method, path and body replays that answer with `Idempotent-Replayed:
  true`; the same key with another request is a 422 naming the header. A
  request that fails on the platform's side frees its key for a retry.
  Runs after `LagrangeWeb.Api.Bearer`.
  """
  @moduledoc tier: :public
  @behaviour Plug

  import Plug.Conn

  alias Lagrange.Accounts
  alias LagrangeWeb.Api.Errors
  alias LagrangeWeb.Plugs.RawBody

  @mutations ~w(POST PUT PATCH DELETE)

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(%Plug.Conn{method: method, assigns: %{api_token: token, scope: scope}} = conn, _opts)
      when method in @mutations do
    case get_req_header(conn, "idempotency-key") do
      [key | _] when key != "" -> idempotent(conn, token, scope, key, fingerprint(conn))
      _none -> conn
    end
  end

  def call(conn, _opts), do: conn

  defp idempotent(conn, token, scope, key, fingerprint) do
    case Accounts.claim_idempotency_key(token.id, key, fingerprint, scope: scope) do
      {:ok, claim} ->
        register_before_send(conn, &settle(&1, claim, scope))

      {:error, _taken} ->
        case Accounts.idempotency_key(token.id, key, scope: scope) do
          {:ok, %{fingerprint: ^fingerprint, status: status, body: body}}
          when is_integer(status) ->
            conn
            |> put_resp_content_type(Errors.media_type(), nil)
            |> put_resp_header("idempotent-replayed", "true")
            |> send_resp(status, body || "")
            |> halt()

          {:ok, %{fingerprint: ^fingerprint}} ->
            conn
            |> put_resp_header("retry-after", "1")
            |> Errors.send_errors(409, [
              Errors.error(409,
                code: "idempotency_key_in_progress",
                detail: "A request with this Idempotency-Key is still running.",
                source: %{"header" => "Idempotency-Key"}
              )
            ])

          _other_request ->
            Errors.send_errors(conn, 422, [
              Errors.error(422,
                code: "idempotency_key_reused",
                detail:
                  "This Idempotency-Key was sent with another request; use a new key for a new request.",
                source: %{"header" => "Idempotency-Key"}
              )
            ])
        end
    end
  end

  defp settle(%Plug.Conn{status: status} = conn, claim, scope) when status >= 500 do
    _ = Accounts.release_idempotency_key(claim, scope: scope)
    conn
  end

  defp settle(%Plug.Conn{status: status, resp_body: body} = conn, claim, scope) do
    _ =
      Accounts.settle_idempotency_key(claim, status, IO.iodata_to_binary(body || ""),
        scope: scope
      )

    conn
  end

  defp fingerprint(conn) do
    :crypto.hash(:sha256, [conn.method, " ", conn.request_path, "\n", RawBody.raw(conn)])
  end
end
