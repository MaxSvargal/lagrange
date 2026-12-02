defmodule LagrangeGen.Resources.Scoped do
  @moduledoc """
  A resource whose rows belong to a person (`account`) or to an organization
  (`organization`): one action per operation, and policies that deny what
  they do not allow.
  """

  alias LagrangeApp.Naming
  alias LagrangeGen.Resources

  @doc "The resource of `entity`, scoped to `scope`, with an action per operation of `operations`."
  def resource(app, entity, operations, scope) when scope in [:account, :organization] do
    name = entity["name"]

    files = LagrangeGen.Traits.file_inputs(entity)

    own =
      for %{"entity" => ^name} = operation <- operations do
        inputs = LagrangeGen.Plan.inputs(entity, operation)

        Map.merge(operation, %{
          "inputs" => inputs -- files,
          "files" => Enum.filter(inputs, &(&1 in files))
        })
      end

    """
    defmodule #{Naming.module(app, name)} do
      @moduledoc \"\"\"
      `#{name}`, as the approved design declared it, #{owner(scope)}.
      \"\"\"

      use Ash.Resource,
        otp_app: :#{app},
        domain: #{Naming.domain(app)},
        data_layer: AshPostgres.DataLayer,
        authorizers: [Ash.Policy.Authorizer]#{extensions(scope)}

      postgres do
        table "#{Resources.table(entity)}"
        repo #{Resources.repo_module(app)}
    #{LagrangeGen.Traits.references(entity)}  end
    #{multitenancy(scope)}#{tenant_isolation(app, scope)}
      actions do
        defaults [:read]
    #{Enum.map_join(own, &action(&1, scope))}  end
    #{LagrangeGen.Traits.changes(app, entity)}
      policies do
    #{policies(app, own, scope)}  end

      attributes do
        #{primary_key(scope)}

    #{Resources.attributes(entity["fields"] || [])}#{owner_attribute(scope)}
        create_timestamp :inserted_at
        update_timestamp :updated_at
      end
    #{relationships(app, entity["relations"] || [], scope)}end
    """
  end

  defp owner(:account), do: "each row the account's that wrote it"
  defp owner(:organization), do: "each row its organization's"

  defp multitenancy(:account), do: ""

  defp multitenancy(:organization) do
    """

      multitenancy do
        strategy :attribute
        attribute :organization_id
      end
    """
  end

  defp extensions(:account), do: ""
  defp extensions(:organization), do: ",\n    extensions: [Lagrange.Resource]"

  defp tenant_isolation(_app, :account), do: ""

  defp tenant_isolation(app, :organization) do
    """

      tenant_isolation do
        isolated?(:by_check)
        reason("members and roles are checked by #{checks(app)}; rows are filtered by organization_id")
      end
    """
  end

  defp primary_key(:account), do: "uuid_primary_key :id"
  defp primary_key(:organization), do: "uuid_v7_primary_key :id"

  defp checks(app), do: Macro.camelize(to_string(app)) <> ".Accounts.Checks"

  defp action(%{"kind" => "create", "slug" => slug} = operation, scope) do
    """

        create :#{slug} do
          description "#{description(operation)}"
          accept #{accepted(operation)}
    #{arguments(operation)}#{if scope == :account, do: "      change relate_actor(:user)\n", else: ""}    end
    """
  end

  defp action(%{"kind" => "update", "slug" => slug} = operation, _scope) do
    """

        update :#{slug} do
          description "#{description(operation)}"
          accept #{accepted(operation)}
          require_atomic? false
    #{arguments(operation)}    end
    """
  end

  defp action(%{"kind" => "delete", "slug" => slug} = operation, _scope) do
    """

        destroy :#{slug} do
          description "#{description(operation)}"
          require_atomic? false
        end
    """
  end

  defp arguments(operation),
    do:
      Enum.map_join(operation["files"] || [], &"      argument :#{&1}, :term, allow_nil?: true\n")

  defp description(%{"slug" => slug}), do: "The operation #{slug}."

  defp accepted(operation), do: LagrangeGen.atoms_source(operation["inputs"] || [])

  defp policies(_app, _operations, :account) do
    """
        policy action_type(:create) do
          authorize_if actor_present()
        end

        policy action_type([:read, :update, :destroy]) do
          authorize_if relates_to_actor_via(:user)
        end
    """
  end

  defp policies(app, operations, :organization) do
    checks = checks(app)

    """
        policy action_type(:read) do
          authorize_if #{checks}.Member
        end
    """ <>
      Enum.map_join(operations, fn %{"slug" => slug} ->
        """

            policy action(:#{slug}) do
              authorize_if {#{checks}.Role, operation: :#{slug}}
            end
        """
      end)
  end

  defp owner_attribute(:account), do: ""

  defp owner_attribute(:organization) do
    """

        attribute :organization_id, :uuid do
          allow_nil? false
          public? false
        end
    """
  end

  defp relationships(app, relations, scope) do
    declared = Resources.relationships(app, relations)

    case scope do
      :organization ->
        declared

      :account ->
        user = """
            belongs_to :user, #{Macro.camelize(to_string(app))}.Accounts.User do
              allow_nil? false
              public? false
            end
        """

        if declared == "",
          do: "\n  relationships do\n" <> user <> "  end\n",
          else: String.replace(declared, "  relationships do\n", "  relationships do\n" <> user)
    end
  end
end
