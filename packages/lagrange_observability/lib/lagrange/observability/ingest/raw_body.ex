defmodule Lagrange.Observability.Ingest.RawBody do
  @moduledoc """
  Plugged before `Plug.Parsers`, it leaves an `/observe/v1` body unread, so
  `Lagrange.Observability.Ingest` reads it itself, a gzip one included
  (`observability/FR-030`).
  """
  @moduledoc tier: :public
  @behaviour Plug

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(%{path_info: ["observe", "v1" | _], body_params: %Plug.Conn.Unfetched{}} = conn, _),
    do: %{conn | body_params: %{}}

  def call(conn, _opts), do: conn
end
