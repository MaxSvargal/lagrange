defmodule AxonnKit.Resources do
  @moduledoc """
  The content domain, its repo and one Ash resource per plan entity
  (`design/FR-330`). The repo carries no credentials: `config/runtime.exs`
  reads them from the environment.
  """

  alias AxonnKit.Naming

  @write_defines [
    {"create", "create", :create},
    {"update", "update", :update},
    {"delete", "destroy", :destroy}
  ]

  @doc "The resource, domain and repo files of `entities`, empty when there are none."
  def files(_app, [], _operations), do: %{}

  def files(app, entities, operations) do
    entities
    |> Map.new(&{resource_path(app, &1["name"]), resource(app, &1)})
    |> Map.put(domain_path(app), domain(app, entities, operations))
    |> Map.put(repo_path(app), repo(app))
  end

  def resource_path(app, name), do: "lib/#{app}/content/#{Naming.slug(name)}.ex"
  def domain_path(app), do: "lib/#{app}/content.ex"
  def repo_path(app), do: "lib/#{app}/repo.ex"
  def repo_module(app), do: "#{Macro.camelize(to_string(app))}.Repo"

  def repo(app) do
    """
    defmodule #{repo_module(app)} do
      @moduledoc \"\"\"
      This application's connection to the database its sandbox already owns.

      No credentials here: `config/runtime.exs` reads them from the
      environment, which is where the platform put the credential it issued
      when the sandbox was provisioned.
      \"\"\"

      use AshPostgres.Repo, otp_app: :#{app}

      @impl true
      def installed_extensions, do: #{inspect(AxonnKit.Extensions.installed())}

      @impl true
      def min_pg_version, do: %Version{major: 14, minor: 0, patch: 0}
    end
    """
  end

  def domain(app, entities, operations) do
    resources =
      Enum.map_join(entities, "\n", fn entity ->
        "    resource #{Naming.module(app, entity["name"])} do\n" <>
          defines(entity, operations) <> "    end"
      end)

    """
    defmodule #{Naming.domain(app)} do
      @moduledoc \"\"\"
      The entities the approved design named, and nothing else.
      \"\"\"

      use Ash.Domain, otp_app: :#{app}

      resources do
    #{resources}
      end
    end
    """
  end

  def defines(entity, operations) do
    name = entity["name"]
    table = table(entity)
    named = for %{"entity" => ^name, "kind" => kind} <- operations, into: MapSet.new(), do: kind

    writes =
      for {kind, verb, action} <- @write_defines, MapSet.member?(named, kind) do
        "      define :#{verb}_#{Naming.slug(name)}, action: :#{action}\n"
      end

    Enum.join([
      "      define :list_#{table}, action: :read\n",
      "      define :list_#{table}_for_visitor, action: :for_visitor, args: [:visitor_id]\n"
      | writes
    ])
  end

  def resource(app, entity) do
    """
    defmodule #{Naming.module(app, entity["name"])} do
      @moduledoc \"\"\"
      `#{entity["name"]}`, as the approved design declared it.
      \"\"\"

      use Ash.Resource,
        otp_app: :#{app},
        domain: #{Naming.domain(app)},
        data_layer: AshPostgres.DataLayer

      postgres do
        table "#{table(entity)}"
        repo #{repo_module(app)}
      end

      actions do
        defaults [:read, :destroy, create: :*, update: :*]
        default_accept :*

        # A visitor's own rows and the design's seeded ones, filtered in the
        # query rather than after it. A seeded row has no
        # visitor, and keeping it is what leaves the page the design drew
        # populated for someone who has written nothing yet.
        read :for_visitor do
          argument :visitor_id, :string, allow_nil?: false
          filter expr(is_nil(visitor_id) or visitor_id == ^arg(:visitor_id))
        end
      end

      attributes do
        uuid_primary_key :id

    #{attributes(entity["fields"] || [])}
        # Who this row belongs to, for the operations to scope themselves by.
        # `public? false` is the guarantee: `create: :*`
        # and `update: :*` accept public attributes, so no parameter a client
        # sends can ever set it -- the controller writes it from the session.
        attribute :visitor_id, :string do
          allow_nil? true
          public? false
        end

        create_timestamp :inserted_at
        update_timestamp :updated_at
      end
    #{relationships(app, entity["relations"] || [])}end
    """
  end

  defp table(entity), do: entity["table"] || Naming.table(entity["name"])

  defp attributes(fields) do
    Enum.map_join(fields, "\n", fn field ->
      "    attribute :#{field["name"]}, :#{field["type"] || "string"} do\n" <>
        "      allow_nil? #{field["required"] != true}\n" <>
        default(field["default"]) <>
        "      public? true\n" <>
        "    end\n"
    end)
  end

  defp default(nil), do: ""
  defp default(value), do: "      default #{inspect(value)}\n"

  defp relationships(_app, []), do: "\n"

  defp relationships(app, relations) do
    declared =
      Enum.map_join(relations, "\n", fn relation ->
        target = Naming.module(app, relation["target"])

        case relation["kind"] do
          "belongs_to" ->
            "    belongs_to :#{relation["name"]}, #{target} do\n" <>
              "      allow_nil? true\n" <>
              "      public? true\n" <>
              "    end"

          "has_many" ->
            "    has_many :#{relation["name"]}, #{target} do\n" <>
              "      public? true\n" <>
              "    end"
        end
      end)

    "\n  relationships do\n#{declared}\n  end\n"
  end
end
