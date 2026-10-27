defmodule LagrangeGen.Build do
  @moduledoc """
  The pure builders a plan is rendered through: resources, the operations
  dispatcher, page assigns, one form and one test per operation, record
  pages, list controls, and the test samples (`design/FR-330`).
  """

  alias LagrangeApp.Naming

  @doc "The files `plan` builds for `opts[:app]`."
  def files(plan, opts) do
    app = Keyword.fetch!(opts, :app)
    names = Naming.names(app)
    base = Naming.base(plan.render)
    operations = Enum.map(plan.operations, &operation(app, plan.entities, &1))

    [
      LagrangeGen.Resources.files(app, plan.entities, plan.operations),
      web(app, names, base, plan, operations)
    ]
    |> Enum.reduce(%{}, &Map.merge(&2, &1))
  end

  @doc "A plan operation in the shape the builders take."
  def operation(app, entities, entry) do
    entity = Enum.find(entities, %{}, &(&1["name"] == entry["entity"]))
    inputs = if(entry["kind"] == "delete", do: [], else: LagrangeGen.Plan.inputs(entity, entry))
    files = LagrangeGen.Traits.file_inputs(entity)

    %{
      slug: entry["slug"],
      kind: String.to_existing_atom(entry["kind"]),
      entity: entry["entity"],
      resource: LagrangeGen.Source.raw(Naming.module(app, entry["entity"])),
      table: entity["table"] || Naming.table(entry["entity"]),
      inputs: inputs -- files,
      files: Enum.filter(inputs, &(&1 in files)),
      fields: Map.new(entity["fields"] || [], &{&1["name"], &1}),
      links: links(entities, entity),
      page: entry["page"] || "/",
      scope: LagrangeGen.Plan.scope(entity),
      follows: entity["follows"],
      record: LagrangeGen.RecordPages.path(entity)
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
        LagrangeGen.PageData.source(names.web, names.domain, [], plan.operations)
    }
  end

  defp web(app, names, base, plan, operations) do
    dir = "lib/#{app}_web"

    %{
      "#{dir}/operations.ex" => operations_source(names, plan, operations),
      "#{dir}/page_data.ex" => page_data_source(names, plan),
      LagrangeGen.Samples.path() => LagrangeGen.Samples.source(names.web)
    }
    |> Map.merge(Map.new(operations, &form(dir, names, page_base(plan, base, &1), &1)))
    |> Map.merge(Map.new(operations, &test(app, names, page_base(plan, base, &1), &1)))
    |> Map.merge(view_tests(app, names, plan.entities))
    |> Map.merge(LagrangeGen.RecordPages.files(app, names, plan, operations))
    |> Map.merge(LagrangeGen.Lists.files(app, names, plan))
    |> Map.merge(uploads(dir, names, base, plan))
  end

  defp uploads(dir, names, :app, plan),
    do: %{"#{dir}/uploads.ex" => LagrangeGen.Uploads.source(names.web, plan)}

  defp uploads(_dir, _names, _base, _plan), do: %{}

  defp page_base(%{pages: []}, base, _operation), do: base
  defp page_base(plan, _base, operation), do: LagrangeGen.Plan.page_base(plan, operation.page)

  defp view_tests(app, names, entities) do
    for entity <- entities,
        source = LagrangeGen.ViewTest.source(names, app, entity),
        into: %{},
        do: {LagrangeGen.ViewTest.path(app, entity["table"] || Naming.table(entity["name"])), source}
  end

  defp operations_source(names, plan, operations) do
    if LagrangeGen.Plan.accounts?(plan),
      do: LagrangeGen.Operations.Scoped.source(names.web, operations),
      else: LagrangeGen.Operations.source(names.web, operations)
  end

  defp page_data_source(names, plan) do
    if LagrangeGen.Plan.accounts?(plan),
      do:
        LagrangeGen.PageData.source(
          names.web,
          names.domain,
          plan.entities,
          plan.operations,
          :accounts
        ),
      else: LagrangeGen.PageData.source(names.web, names.domain, plan.entities, plan.operations)
  end

  @doc "Where an operation's form component goes."
  def form_path(app, slug), do: "lib/#{app}_web/forms/#{slug}.ex"

  @doc "Where an operation's test goes."
  def test_path(app, slug), do: "test/#{app}_web/operations/#{slug}_test.exs"

  defp form(dir, names, base, operation) do
    {"#{dir}/forms/#{operation.slug}.ex", LagrangeGen.Forms.component(names.web, base, operation)}
  end

  defp test(app, names, base, operation) do
    {test_path(app, operation.slug), LagrangeGen.OperationTest.source(names, base, operation)}
  end
end
