defmodule MyApp.Assistant do
  @moduledoc """
  The chat's tools, each acting as the person asking:
  reads of the resources with policies, and the operations as proposals
  that run only when the person confirms them.
  """

  require Ash.Query
  require Logger

  @domain MyApp.Content
  @operations MyAppWeb.Operations
  @rows 50
  @pending 64
  @searchable []

  @doc "The tools offered to the model for `person`."
  def tools(person) do
    reads =
      if signed_in?(person),
        do: Enum.map(readable(), &read_tool/1),
        else: []

    reads ++ Enum.map(operations(), &operation_tool/1)
  end

  @doc "Runs the tool `name` for `person`: a read's rows, or an operation's proposal."
  def run(person, "list_" <> table = name, _input) do
    case Enum.find(readable(), &(table(&1) == table)) do
      nil -> {:error, "There is no tool #{name}."}
      resource -> read(resource, person)
    end
  end

  def run(_person, name, input) do
    case Enum.find(operations(), &(Atom.to_string(&1.slug) == name)) do
      nil ->
        {:error, "There is no tool #{name}."}

      operation ->
        inputs = Map.take(input || %{}, ["id" | operation.inputs])

        {:proposal,
         %{"operation" => name, "inputs" => inputs, "summary" => summary(operation, inputs)}}
    end
  end

  @doc "Runs a confirmed proposal as `person`."
  def confirm(person, %{"operation" => name, "inputs" => inputs}) do
    case Enum.find(operations(), &(Atom.to_string(&1.slug) == name)) do
      nil -> {:refused, ["That action no longer exists."]}
      operation -> apply(@operations, :run, [operation.slug, inputs, person])
    end
  end

  def confirm(_person, _proposal), do: {:refused, ["Nothing to confirm."]}

  @doc """
  The rows closest to `question` that `person` may read, as passages
  for the model. Without embeddings or the `vector` extension, none.
  """
  def passages(_person, question) when question in [nil, ""], do: []

  def passages(person, question) do
    case Enum.filter(@searchable, fn {resource, _fields} -> resource in readable() end) do
      [] ->
        []

      searchable ->
        passages(searchable, person, question)
    end
  end

  defp passages(searchable, person, question) do
    case LagrangeAi.Gateway.embed([question]) do
      {:ok, [vector]} ->
        Enum.flat_map(searchable, &nearest(&1, person, vector))

      {:error, reason} ->
        Logger.warning("the question was not embedded: #{inspect(reason)}")
        []
    end
  end

  defp nearest({resource, fields}, person, vector) do
    scope = scope(person)
    embed_pending(resource, fields, scope)

    resource
    |> Ash.Query.for_read(:nearest, %{query: vector}, scope)
    |> Ash.read()
    |> case do
      {:ok, rows} ->
        Enum.map(rows, &"#{entity(resource)}: #{text(&1, fields)}")

      {:error, error} ->
        unavailable(resource, error)
    end
  rescue
    error -> unavailable(resource, error)
  end

  defp embed_pending(resource, fields, scope) do
    with {:ok, [_ | _] = rows} <-
           resource
           |> Ash.Query.filter(is_nil(embedding))
           |> Ash.Query.limit(@pending)
           |> Ash.read(scope),
         {:ok, vectors} <- LagrangeAi.Gateway.embed(Enum.map(rows, &text(&1, fields))) do
      for {row, vector} <- Enum.zip(rows, vectors) do
        Ash.update(row, %{embedding: Enum.map(vector, &(&1 * 1.0))},
          action: :embed,
          authorize?: false,
          tenant: scope[:tenant]
        )
      end
    end
  end

  defp unavailable(resource, error) do
    Logger.warning(
      "retrieval over #{entity(resource)} is unavailable, so the chat answers without passages: " <>
        if(is_exception(error), do: Exception.message(error), else: inspect(error))
    )

    []
  end

  defp text(row, fields), do: Enum.map_join(fields, "\n", &to_string(Map.get(row, &1) || ""))

  defp scope(person),
    do: [actor: Map.get(person, :user), tenant: Map.get(person, :organization_id)]

  defp read(resource, person) do
    resource
    |> Ash.Query.limit(@rows)
    |> Ash.read(scope(person))
    |> case do
      {:ok, rows} -> {:result, Enum.map(rows, &row(resource, &1))}
      {:error, _refused} -> {:error, "You may not read these."}
    end
  end

  defp row(resource, record) do
    for attribute <- Ash.Resource.Info.public_attributes(resource),
        into: %{"id" => to_string(record.id)},
        do: {Atom.to_string(attribute.name), plain(Map.get(record, attribute.name))}
  end

  defp plain(value)
       when is_binary(value) or is_number(value) or is_boolean(value) or is_nil(value),
       do: value

  defp plain(value) when is_atom(value), do: Atom.to_string(value)
  defp plain(value) when is_list(value), do: Enum.map(value, &plain/1)

  defp plain(value) do
    if String.Chars.impl_for(value), do: to_string(value), else: inspect(value)
  end

  defp read_tool(resource) do
    %{
      "name" => "list_" <> table(resource),
      "description" =>
        "The #{entity(resource)} records the person may read, up to #{@rows}, each with its id.",
      "input_schema" => %{"type" => "object", "properties" => %{}}
    }
  end

  defp operation_tool(operation) do
    inputs =
      if operation.kind in [:update, :destroy],
        do: ["id" | operation.inputs],
        else: operation.inputs

    %{
      "name" => Atom.to_string(operation.slug),
      "description" =>
        "Proposes to #{operation.kind} a #{entity(operation.entity)}. Nothing changes until " <>
          "the person confirms it in the chat." <>
          if("id" in inputs, do: " `id` is the record's id from a list tool.", else: ""),
      "input_schema" => %{
        "type" => "object",
        "properties" => Map.new(inputs, &{&1, %{"description" => &1}})
      }
    }
  end

  defp summary(operation, inputs) do
    values =
      inputs
      |> Map.drop(["id"])
      |> Enum.map_join(", ", fn {name, value} -> "#{name}: #{plain(value)}" end)

    "#{String.capitalize(Atom.to_string(operation.kind))} #{entity(operation.entity)}" <>
      if(values == "", do: "", else: " (#{values})")
  end

  defp readable do
    for resource <- Ash.Domain.Info.resources(@domain),
        Ash.Policy.Authorizer in Ash.Resource.Info.authorizers(resource),
        Ash.Resource.Info.primary_action(resource, :read),
        do: resource
  end

  defp operations do
    if Code.ensure_loaded?(@operations) and function_exported?(@operations, :operations, 0),
      do: apply(@operations, :operations, []),
      else: []
  end

  defp signed_in?(person), do: match?(%{id: _}, Map.get(person, :user))

  defp table(resource), do: AshPostgres.DataLayer.Info.table(resource)

  defp entity(resource), do: resource |> Module.split() |> List.last()
end
