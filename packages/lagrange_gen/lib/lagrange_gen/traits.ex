defmodule LagrangeGen.Traits do
  @moduledoc """
  The traits a plan entity may carry, each expanded into the entities,
  relations and operations the other builders already build: `stages`
  (`design/FR-372`), `notes` (`design/FR-373`), `assignee`
  (`design/FR-374`) and `files` (`design/FR-375`).
  """

  alias LagrangeApp.Naming
  alias LagrangeGen.Plan

  @names ~w(stages notes assignee files)
  @megabyte 1_048_576

  @doc "The traits the kit builds."
  def names, do: @names

  @doc """
  The traits of `entity`, name to its settings, from its `traits` entry: a
  map (`{"stages": {"field": "stage"}, "notes": true}`) or a list of names
  or `{"name": ...}` objects. Unknown names and `false` are left out. An
  entity with a field of type `file` carries `files`.
  """
  def of(entity) do
    traits = declared(entity)

    if file_inputs(entity) != [] and not Map.has_key?(traits, "files"),
      do: Map.put(traits, "files", %{}),
      else: traits
  end

  defp declared(entity) do
    case entity["traits"] do
      %{} = traits ->
        for {name, settings} <- traits,
            to_string(name) in @names,
            settings not in [false, nil],
            into: %{},
            do: {to_string(name), settings(settings)}

      [_ | _] = traits ->
        for trait <- traits, {name, settings} = named(trait), name in @names, into: %{} do
          {name, settings}
        end

      _none ->
        %{}
    end
  end

  defp named(name) when is_binary(name), do: {name, %{}}
  defp named(%{"name" => name} = trait), do: {to_string(name), Map.delete(trait, "name")}
  defp named(_trait), do: {nil, %{}}

  defp settings(%{} = settings), do: settings
  defp settings(_true), do: %{}

  @doc """
  `entity`'s stages: the choice field they move along, its values in order
  and those the plan marks closed; nil when it carries no `stages` or has no
  choice field with values.
  """
  def stages(entity) do
    with %{} = settings <- of(entity)["stages"],
         %{"name" => field, "values" => [_ | _] = values} <- stage_field(entity, settings) do
      closed = Enum.filter(List.wrap(settings["closed"]), &(&1 in values))
      %{field: field, values: values, closed: closed}
    else
      _none -> nil
    end
  end

  defp stage_field(entity, settings) do
    choices = for %{"type" => "choice", "values" => [_ | _]} = f <- entity["fields"] || [], do: f
    Enum.find(choices, &(&1["name"] == settings["field"])) || List.first(choices)
  end

  @doc "The entity holding `host`'s stage moves."
  def history(host), do: host["name"] <> "StageChange"

  @doc "The operation that moves a `host` along its stages."
  def move(host), do: "move_" <> Naming.slug(host["name"])

  @doc "The entity holding `host`'s notes, when it carries `notes`; else nil."
  def notes(host), do: if(Map.has_key?(of(host), "notes"), do: host["name"] <> "Note")

  @doc """
  Whether `host`'s records are assigned to members: it carries `assignee`
  and its rows are an organization's.
  """
  def assignee?(host),
    do: Map.has_key?(of(host), "assignee") and Plan.scope(host) == "organization"

  @doc "The operation that assigns a `host` to a member."
  def assign(host), do: "assign_" <> Naming.slug(host["name"])

  @doc "The views of `host`'s rows besides its list: `board` and `assigned`."
  def views(host) do
    for {view, carried?} <- [{"board", stages(host) != nil}, {"assigned", assignee?(host)}],
        carried?,
        do: view
  end

  @doc """
  `host`'s attached files: the fields its forms send them in (its fields
  of type `file` and the one `field` names, `file` when there are none),
  their size limit in bytes (`max_mb`, 10 MB unless given) and the
  extensions or content types they allow (`types`, any when none); nil
  when it carries no `files`.
  """
  def files(host) do
    with %{} = settings <- of(host)["files"] do
      named =
        for name <- List.wrap(settings["field"]),
            is_binary(name),
            name != "",
            do: Naming.slug(name)

      %{
        fields: with([] <- Enum.uniq(file_inputs(host) ++ named), do: ["file"]),
        max_bytes: max_bytes(settings["max_mb"]),
        types: for(type <- List.wrap(settings["types"]), is_binary(type), do: type)
      }
    end
  end

  defp max_bytes(mb) when is_number(mb) and mb > 0, do: round(mb * @megabyte)
  defp max_bytes(_mb), do: 10 * @megabyte

  @doc "The entity holding `host`'s attached files."
  def file_entity(host), do: host["name"] <> "File"

  @doc "The column a file row names its record by."
  def file_link(host), do: Naming.slug(host["name"]) <> "_id"

  @doc "The operation that adds a note to a `host`."
  def add_note(host), do: "add_" <> Naming.slug(host["name"]) <> "_note"

  @doc """
  `plan` with each entity's traits expanded. Expanding twice gives the
  same plan: an entry a trait adds is replaced, an operation the plan
  already names is kept.
  """
  def expand(%Plan{} = plan) do
    Enum.reduce(plan.entities, plan, fn entity, plan ->
      Enum.reduce(of(entity), plan, fn {trait, settings}, plan ->
        expanded(trait, host(plan, entity["name"]), settings, plan)
      end)
    end)
  end

  defp host(plan, name), do: Enum.find(plan.entities, &(&1["name"] == name))

  defp expanded("stages", host, _settings, plan) do
    case stages(host) do
      nil ->
        plan

      %{field: field} ->
        history = history(host)

        plan
        |> put_entity(host |> Map.put("record_page", true) |> related("stage_changes", history))
        |> put_entity(
          owned(host, %{
            "name" => history,
            "source" => "trait",
            "fields" => [
              %{"name" => "from_stage", "type" => "string"},
              %{"name" => "to_stage", "type" => "string"},
              %{"name" => "moved_by", "type" => "string"},
              %{"name" => "moved_at", "type" => "datetime"}
            ],
            "relations" => [
              %{
                "kind" => "belongs_to",
                "name" => Naming.slug(host["name"]),
                "target" => host["name"]
              }
            ]
          })
        )
        |> put_operation(%{
          "slug" => move(host),
          "entity" => host["name"],
          "kind" => "update",
          "inputs" => [field],
          "page" => record_page(host),
          "source" => "trait"
        })
    end
  end

  defp expanded("notes", host, _settings, plan) do
    note = notes(host)
    link = Naming.slug(host["name"])

    plan
    |> put_entity(host |> Map.put("record_page", true) |> related("notes", note))
    |> put_entity(
      owned(host, %{
        "name" => note,
        "source" => "trait",
        "trait" => "notes",
        "fields" => [
          %{"name" => "body", "type" => "text", "required" => true},
          %{"name" => "author", "type" => "string"}
        ],
        "relations" => [%{"kind" => "belongs_to", "name" => link, "target" => host["name"]}]
      })
    )
    |> put_operation(%{
      "slug" => add_note(host),
      "entity" => note,
      "kind" => "create",
      "inputs" => ["body", link],
      "page" => record_page(host),
      "source" => "trait"
    })
  end

  defp expanded("assignee", host, _settings, plan) do
    if assignee?(host) do
      fields = host["fields"] || []

      fields =
        if Enum.any?(fields, &(&1["name"] == "assignee_id")),
          do: fields,
          else: fields ++ [%{"name" => "assignee_id", "type" => "member"}]

      plan
      |> put_entity(host |> Map.put("record_page", true) |> Map.put("fields", fields))
      |> put_operation(%{
        "slug" => assign(host),
        "entity" => host["name"],
        "kind" => "update",
        "inputs" => ["assignee_id"],
        "page" => record_page(host),
        "source" => "trait"
      })
    else
      plan
    end
  end

  defp expanded("files", host, _settings, plan) do
    %{fields: names, types: types} = files(host)
    file = if types == [], do: %{"type" => "file"}, else: %{"type" => "file", "types" => types}

    fields =
      Enum.reduce(names, host["fields"] || [], fn field, fields ->
        if Enum.any?(fields, &(&1["name"] == field)),
          do: Enum.map(fields, &if(&1["name"] == field, do: Map.merge(&1, file), else: &1)),
          else: fields ++ [Map.put(file, "name", field)]
      end)

    plan
    |> put_entity(host |> Map.put("record_page", true) |> Map.put("fields", fields))
    |> put_entity(
      owned(host, %{
        "name" => file_entity(host),
        "source" => "trait",
        "trait" => "files",
        "fields" => [
          %{"name" => "field", "type" => "string"},
          %{"name" => "name", "type" => "string"},
          %{"name" => "content_type", "type" => "string"},
          %{"name" => "size", "type" => "integer"},
          %{"name" => "data", "type" => "binary"}
        ],
        "relations" => [
          %{"kind" => "belongs_to", "name" => Naming.slug(host["name"]), "target" => host["name"]}
        ]
      })
    )
    |> sent_with(host["name"], names)
  end

  defp expanded(_trait, _host, _settings, plan), do: plan

  defp sent_with(plan, name, fields) do
    operations =
      Enum.map(plan.operations, fn
        %{"entity" => ^name, "kind" => kind} = operation when kind in ["create", "update"] ->
          inputs = operation["inputs"] || []
          Map.put(operation, "inputs", inputs ++ (fields -- inputs))

        operation ->
          operation
      end)

    %{plan | operations: operations}
  end

  defp record_page(host), do: "/" <> (host["table"] || Naming.table(host["name"])) <> "/:id"

  defp owned(host, entry) do
    Enum.reduce(~w(scope follows), entry, fn key, entry ->
      case host do
        %{^key => value} when is_binary(value) -> Map.put(entry, key, value)
        _unset -> entry
      end
    end)
  end

  defp related(host, relation, target) do
    relations = host["relations"] || []

    if Enum.any?(relations, &(&1["kind"] == "has_many" and &1["target"] == target)),
      do: host,
      else:
        Map.put(
          host,
          "relations",
          relations ++ [%{"kind" => "has_many", "name" => relation, "target" => target}]
        )
  end

  defp put_entity(plan, entry) do
    case Enum.find_index(plan.entities, &(&1["name"] == entry["name"])) do
      nil -> %{plan | entities: plan.entities ++ [entry]}
      index -> %{plan | entities: List.replace_at(plan.entities, index, entry)}
    end
  end

  defp put_operation(plan, entry) do
    if Enum.any?(plan.operations, &(&1["slug"] == entry["slug"])),
      do: plan,
      else: %{plan | operations: plan.operations ++ [entry]}
  end

  @doc "The `changes` block of `entity`'s resource that its traits need, as source."
  def changes(app, entity) do
    case Enum.reject(
           [
             stage_change(app, entity),
             author_change(entity),
             member_change(app, entity),
             attach_change(app, entity)
           ],
           &is_nil/1
         ) do
      [] -> ""
      changes -> "\n  changes do\n" <> Enum.join(changes) <> "  end\n"
    end
  end

  defp stage_change(app, entity) do
    with %{field: field} <- stages(entity) do
      history = Naming.module(app, history(entity))
      link = Naming.slug(entity["name"]) <> "_id"

      """
          change {LagrangeApp.Traits.StageHistory,
                  field: :#{field}, history: #{history}, link: :#{link}},
                 on: [:update]
      """
    end
  end

  defp author_change(%{"trait" => "notes"}),
    do: "    change {LagrangeApp.Traits.Author, field: :author}, on: [:create]\n"

  defp author_change(_entity), do: nil

  defp member_change(app, entity) do
    if assignee?(entity) do
      teams = Macro.camelize(to_string(app)) <> ".Accounts.Teams"
      "    change {LagrangeApp.Traits.Member, field: :assignee_id, teams: #{teams}}\n"
    end
  end

  defp attach_change(app, entity) do
    with %{fields: fields, max_bytes: max, types: types} <- files(entity) do
      file = Naming.module(app, file_entity(entity))

      Enum.map_join(fields, fn field ->
        """
            change {LagrangeApp.Traits.Attach,
                    field: :#{field}, file: #{file}, link: :#{file_link(entity)}, max_bytes: #{max}, types: #{inspect(types)}},
                   on: [:create, :update]
        """
      end)
    end
  end

  @doc "The arguments a `host`'s create and update actions take its attached file in, as source."
  def file_arguments(host) do
    case files(host) do
      %{fields: fields} ->
        Enum.map_join(fields, &"      argument :#{&1}, :term, allow_nil?: true\n")

      nil ->
        ""
    end
  end

  @doc "The file inputs of a plan entity: its fields of type `file`."
  def file_inputs(entity),
    do: for(%{"type" => "file", "name" => name} <- entity["fields"] || [], do: name)

  @doc "The `references` a file table's `postgres` block needs, as source: removed with its record."
  def references(%{"trait" => "files", "relations" => [%{"name" => link} | _]}) do
    """

        references do
          reference :#{link}, on_delete: :delete
        end
    """
  end

  def references(_entity), do: ""
end
