defmodule AxonnKit.PageData do
  @moduledoc """
  `<App>Web.PageData`: the assigns every page renders from. An operation on
  an entity needs that entity's rows, read for the visitor, among them.
  """

  def ensure_records(igniter, %{kind: :create}), do: igniter

  def ensure_records(igniter, %{table: table}) do
    path = AxonnKit.web_dir(igniter) <> "/page_data.ex"
    read = "#{inspect(AxonnKit.domain(igniter))}.list_#{table}_for_visitor(visitor_id, query)"

    igniter
    |> AxonnKit.insert(
      path,
      "def load(page, visitor_id)",
      "def load(page, _visitor_id)",
      "def load(page, visitor_id)"
    )
    |> AxonnKit.insert(
      path,
      ~r/\b#{table}: records\(/,
      "values: %{}",
      "values: %{},\n      #{table}: records(fn query -> #{read} end)"
    )
    |> AxonnKit.insert(path, "defp records(", ~r/end\s*\z/, """

      defp records(read) do
        case read.(query: [sort: [inserted_at: :asc]]) do
          {:ok, records} -> records
          {:error, _no_backend_yet} -> []
        end
      rescue
        _no_backend_yet -> []
      end
    end
    """)
  end
end
