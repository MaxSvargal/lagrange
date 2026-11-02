defmodule MyAppWeb.ExportController do
  @moduledoc "Every row of a table the signed-in person may read, as CSV, on any plan."

  use MyAppWeb, :controller

  def show(conn, %{"table" => table}) do
    with %{user: %{} = user} = who <- conn.assigns[:who],
         resource when not is_nil(resource) <- resource(table),
         {:ok, rows} <- Ash.read(resource, read_options(resource, user, who)) do
      fields = for attribute <- Ash.Resource.Info.public_attributes(resource), do: attribute.name

      conn
      |> put_resp_content_type("text/csv")
      |> put_resp_header("content-disposition", ~s(attachment; filename="#{table}.csv"))
      |> send_resp(200, csv([Enum.map(fields, &to_string/1) | Enum.map(rows, &row(&1, fields))]))
    else
      nil -> send_resp(conn, 404, "")
      %{} -> redirect(conn, to: "/sign-in")
      _refused -> send_resp(conn, 403, "")
    end
  end

  defp resource(table) do
    MyApp.Content
    |> Ash.Domain.Info.resources()
    |> Enum.find(&(AshPostgres.DataLayer.Info.table(&1) == table))
  end

  defp read_options(resource, user, who) do
    if Ash.Resource.Info.multitenancy_strategy(resource),
      do: [actor: user, tenant: Map.get(who, :organization_id)],
      else: [actor: user]
  end

  defp row(record, fields), do: Enum.map(fields, &cell(Map.get(record, &1)))

  defp cell(nil), do: ""
  defp cell(%DateTime{} = value), do: DateTime.to_iso8601(value)
  defp cell(value) when is_binary(value), do: value
  defp cell(value), do: to_string(value)

  defp csv(rows),
    do:
      Enum.map_join(rows, "", &(Enum.map_join(&1, ",", fn value -> escape(value) end) <> "\r\n"))

  defp escape(value) do
    if String.contains?(value, [",", "\"", "\n", "\r"]),
      do: "\"" <> String.replace(value, "\"", "\"\"") <> "\"",
      else: value
  end
end
