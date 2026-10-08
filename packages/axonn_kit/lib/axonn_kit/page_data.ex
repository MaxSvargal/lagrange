defmodule AxonnKit.PageData do
  @moduledoc """
  `<App>Web.PageData`: the assigns every page renders from. An operation on
  an entity needs that entity's rows, read for the visitor, among them. In
  an application people sign in to, each entity's rows are read as its scope
  says: the account's as the actor, the organization's as its tenant
  (`design/FR-336`, `design/FR-337`).
  """

  alias AxonnKit.Plan

  @doc "The module for an application people sign in to, reading each entity for the `Who` given."
  def source(web, domain, entities, operations, :accounts) do
    written = MapSet.new(operations, & &1["entity"])
    domain = inspect(domain)

    {reads, needs} =
      Enum.map_reduce(entities, MapSet.new(), fn entity, needs ->
        table = entity["table"] || AxonnKit.Naming.table(entity["name"])
        {read, need} = scoped_read(domain, table, entity, MapSet.member?(written, entity["name"]))
        {",\n      #{table}: " <> read, MapSet.union(needs, MapSet.new(need))}
      end)

    reads = Enum.join(reads)

    """
    defmodule #{inspect(web)}.PageData do
      @moduledoc "The assigns every page renders from: its records, read for the person or visitor, and no refusal."

      def load(page, #{if reads =~ "who", do: "who", else: "_who"}) do
        %{
          page: page,
          errors: %{},
          values: %{}#{reads}
        }
      end
    #{if entities == [], do: "", else: scoped_helpers(needs) <> records()}end
    """
  end

  defp scoped_read(domain, table, entity, written?) do
    case {Plan.scope(entity), entity["follows"], written?} do
      {"organization", _follows, _written} ->
        {"as(member(who), fn opts -> #{domain}.list_#{table}(opts) end)", [:as, :member]}

      {"account", _follows, _written} ->
        {"as(person(who), fn opts -> #{domain}.list_#{table}(opts) end)", [:as, :person]}

      {_visitor, "account", true} ->
        {"records(fn query -> #{domain}.list_#{table}_for_person(who.visitor_id, user_id(who), query) end)",
         [:user_id]}

      {_visitor, _follows, true} ->
        {"records(fn query -> #{domain}.list_#{table}_for_visitor(who.visitor_id, query) end)", []}

      {_visitor, _follows, false} ->
        {"records(fn query -> #{domain}.list_#{table}(query) end)", []}
    end
  end

  @helpers [
    as: """

      defp as(nil, _read), do: []
      defp as(scope, read), do: records(&read.(&1 ++ scope))
    """,
    person: """

      defp person(%{user: %{} = user}), do: [actor: user]
      defp person(_who), do: nil
    """,
    member: """

      defp member(%{user: %{} = user, organization_id: organization}) when is_binary(organization),
        do: [actor: user, tenant: organization]

      defp member(_who), do: nil
    """,
    user_id: """

      defp user_id(%{user: %{id: id}}), do: id
      defp user_id(_who), do: nil
    """
  ]

  defp scoped_helpers(needs) do
    for {need, source} <- @helpers, MapSet.member?(needs, need), into: "", do: source
  end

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
