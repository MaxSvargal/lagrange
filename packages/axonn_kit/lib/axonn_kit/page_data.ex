defmodule AxonnKit.PageData do
  @moduledoc """
  `<App>Web.PageData`: the assigns every page renders from. An operation on
  an entity needs that entity's rows, read for the visitor, among them.
  """

  @doc "The whole module, reading every entity's rows for the visitor its operations write for."
  def source(web, domain, entities, operations) do
    written = MapSet.new(operations, & &1["entity"])

    reads =
      Enum.map_join(entities, "", fn entity ->
        table = entity["table"] || AxonnKit.Naming.table(entity["name"])

        call =
          if MapSet.member?(written, entity["name"]),
            do: "#{inspect(domain)}.list_#{table}_for_visitor(visitor_id, query)",
            else: "#{inspect(domain)}.list_#{table}(query)"

        ",\n      #{table}: records(fn query -> #{call} end)"
      end)

    visitor = if reads =~ "visitor_id,", do: "visitor_id", else: "_visitor_id"

    """
    defmodule #{inspect(web)}.PageData do
      @moduledoc "The assigns every page renders from: its records, read for the visitor, and no refusal."

      def load(page, #{visitor}) do
        %{
          page: page,
          errors: %{},
          values: %{}#{reads}
        }
      end
    #{if entities == [], do: "", else: records()}end
    """
  end

  defp records do
    """

      defp records(read) do
        case read.(query: [sort: [inserted_at: :asc]]) do
          {:ok, records} -> records
          {:error, error} -> unread(error)
        end
      rescue
        error -> unread(error)
      end

      defp unread(error) do
        require Logger
        Logger.warning("page rows could not be read: " <> Exception.format_banner(:error, error))
        []
      end
    """
  end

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
    |> AxonnKit.insert(path, "defp records(", ~r/end\s*\z/, records() <> "end\n")
  end
end
