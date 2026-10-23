defmodule AxonnGen.Build do
  @moduledoc """
  The pure builders a plan is rendered through: resources, the operations
  dispatcher, page assigns, one form and one test per operation, record
  pages, list controls, and the test samples (`design/FR-330`).
  """

  alias AxonnApp.Naming

  @doc "The files `plan` builds for `opts[:app]`."
  def files(plan, opts) do
    app = Keyword.fetch!(opts, :app)
    names = Naming.names(app)
    base = Naming.base(plan.render)
    operations = Enum.map(plan.operations, &operation(app, plan.entities, &1))

    [
      AxonnGen.Resources.files(app, plan.entities, plan.operations),
      web(app, names, base, plan, operations)
    ]
    |> Enum.reduce(%{}, &Map.merge(&2, &1))
  end

  @doc "A plan operation in the shape the builders take."
  def operation(app, entities, entry) do
    entity = Enum.find(entities, %{}, &(&1["name"] == entry["entity"]))
    inputs = if(entry["kind"] == "delete", do: [], else: AxonnGen.Plan.inputs(entity, entry))
    files = AxonnGen.Traits.file_inputs(entity)

    %{
      slug: entry["slug"],
      kind: String.to_existing_atom(entry["kind"]),
      entity: entry["entity"],
      resource: Module.concat([Naming.module(app, entry["entity"])]),
      table: entity["table"] || Naming.table(entry["entity"]),
      inputs: inputs -- files,
      files: Enum.filter(inputs, &(&1 in files)),
      fields: Map.new(entity["fields"] || [], &{&1["name"], &1}),
      links: links(entities, entity),
      page: entry["page"] || "/",
      scope: AxonnGen.Plan.scope(entity),
      follows: entity["follows"],
      record: AxonnGen.RecordPages.path(entity)
    }
  end

  defp links(entities, entity) do
    for %{"kind" => "belongs_to", "name" => link, "target" => name} <- entity["relations"] || [],
        target = Enum.find(entities, &(&1["name"] == name)),
        into: %{} do
      label =
        Enum.find_value(target["fields"] || [], "id", fn field ->
          if field["type"] in [nil, "string", "text"], do: field["name"]
        end)

      {link <> "_id", %{table: target["table"] || Naming.table(name), label: label}}
    end
  end

  defp web(_app, _names, :blank, _plan, _operations), do: %{}

  defp web(app, names, _base, %{entities: []} = plan, _operations) do
    %{
      "lib/#{app}_web/page_data.ex" =>
        AxonnGen.PageData.source(names.web, names.domain, [], plan.operations)
    }
  end

  defp web(app, names, base, plan, operations) do
    dir = "lib/#{app}_web"

    %{
      "#{dir}/operations.ex" => operations_source(names, plan, operations),
      "#{dir}/page_data.ex" => page_data_source(names, plan),
      AxonnGen.Samples.path() => AxonnGen.Samples.source(names.web)
    }
    |> Map.merge(Map.new(operations, &form(dir, names, page_base(plan, base, &1), &1)))
    |> Map.merge(Map.new(operations, &test(app, names, page_base(plan, base, &1), &1)))
    |> Map.merge(view_tests(app, names, plan.entities))
    |> Map.merge(AxonnGen.RecordPages.files(app, names, plan, operations))
    |> Map.merge(AxonnGen.Lists.files(app, names, plan))
    |> Map.merge(uploads(dir, names, base, plan))
  end

  defp uploads(dir, names, :app, plan),
    do: %{"#{dir}/uploads.ex" => AxonnGen.Uploads.source(names.web, plan)}

  defp uploads(_dir, _names, _base, _plan), do: %{}

  defp page_base(%{pages: []}, base, _operation), do: base
  defp page_base(plan, _base, operation), do: AxonnGen.Plan.page_base(plan, operation.page)

  defp view_tests(app, names, entities) do
    for entity <- entities,
        source = AxonnGen.ViewTest.source(names, app, entity),
        into: %{},
        do: {AxonnGen.ViewTest.path(app, entity["table"] || Naming.table(entity["name"])), source}
  end

  defp operations_source(names, plan, operations) do
    if AxonnGen.Plan.accounts?(plan),
      do: AxonnGen.Operations.Scoped.source(names.web, operations),
      else: AxonnGen.Operations.source(names.web, operations)
  end

  defp page_data_source(names, plan) do
    if AxonnGen.Plan.accounts?(plan),
      do:
        AxonnGen.PageData.source(
          names.web,
          names.domain,
          plan.entities,
          plan.operations,
          :accounts
        ),
      else: AxonnGen.PageData.source(names.web, names.domain, plan.entities, plan.operations)
  end

  @doc "Where an operation's form component goes."
  def form_path(app, slug), do: "lib/#{app}_web/forms/#{slug}.ex"

  @doc "Where an operation's test goes."
  def test_path(app, slug), do: "test/#{app}_web/operations/#{slug}_test.exs"

  defp form(dir, names, base, operation) do
    {"#{dir}/forms/#{operation.slug}.ex", AxonnGen.Forms.component(names.web, base, operation)}
  end

  defp test(app, names, base, operation) do
    {test_path(app, operation.slug), AxonnGen.OperationTest.source(names, base, operation)}
  end
end
