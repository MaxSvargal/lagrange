defmodule LagrangeWeb.Api.RateLimit do
  @moduledoc """
  Counts v1 API requests per token against
  `Lagrange.Metering.Bounds.api_requests_per_minute/0`; the request past it is
  a 429 with `Retry-After` in seconds (`api/FR-008`). Runs after
  `LagrangeWeb.Api.Bearer`.
  """
  @moduledoc tier: :public
  @behaviour Plug

  import Plug.Conn

  alias LagrangeWeb.Api.Errors

  @window_ms 60_000

  defmodule Counter do
    @moduledoc "The per-node request counter behind `LagrangeWeb.Api.RateLimit`."
    @moduledoc tier: :public
    use Hammer, backend: :ets
  end

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(%Plug.Conn{assigns: %{api_token: token}} = conn, _opts) do
    limit = Lagrange.Metering.Bounds.api_requests_per_minute()

    case Counter.hit("api:" <> token.id, @window_ms, limit) do
      {:allow, _count} ->
        conn

      {:deny, retry_ms} ->
        seconds = retry_ms |> div(1_000) |> max(1) |> min(div(@window_ms, 1_000))

        conn
        |> put_resp_header("retry-after", Integer.to_string(seconds))
        |> Errors.send_errors(429, [
          Errors.error(429,
            code: "rate_limited",
            detail: "This token made #{limit} requests this minute; retry in #{seconds} s."
          )
        ])
    end
  end

  def call(conn, _opts), do: conn
end
