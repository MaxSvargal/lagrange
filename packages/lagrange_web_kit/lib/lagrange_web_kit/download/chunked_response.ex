defmodule LagrangeWebKit.Download.ChunkedResponse do
  @moduledoc """
  A response the store streams into (`assets/FR-018`): the status and headers
  are sent with the first bytes, so a store that refuses leaves the conn
  unsent for the refusal's own answer.
  """
  @moduledoc tier: :internal
  @enforce_keys [:conn, :status]
  defstruct [:conn, :status]

  @type t :: %__MODULE__{conn: Plug.Conn.t(), status: pos_integer()}

  defimpl Collectable do
    def into(%{conn: conn, status: status}) do
      {Plug.Conn.send_chunked(conn, status), &collect/2}
    end

    defp collect(conn, {:cont, data}) do
      case Plug.Conn.chunk(conn, data) do
        {:ok, conn} -> conn
        {:error, _closed} -> conn
      end
    end

    defp collect(conn, :done), do: conn
    defp collect(conn, :halt), do: conn
  end
end
