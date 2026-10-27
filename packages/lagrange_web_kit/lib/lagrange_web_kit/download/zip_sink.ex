defmodule LagrangeWebKit.Download.ZipSink do
  @moduledoc "A chunked response one zip entry's bytes are collected into, tracking the writer. A closed client throws `:closed`, ending the read."
  @moduledoc tier: :internal
  alias LagrangeWebKit.Download.Zip

  @enforce_keys [:conn, :zip]
  defstruct [:conn, :zip]

  defimpl Collectable do
    def into(%{conn: conn, zip: zip}), do: {{conn, zip}, &collect/2}

    defp collect({conn, zip}, {:cont, data}) do
      {iodata, zip} = Zip.entry_data(zip, data)

      case Plug.Conn.chunk(conn, iodata) do
        {:ok, conn} -> {conn, zip}
        {:error, _closed} -> throw(:closed)
      end
    end

    defp collect({conn, zip}, :done), do: %@for{conn: conn, zip: zip}
    defp collect(_acc, :halt), do: :ok
  end
end
