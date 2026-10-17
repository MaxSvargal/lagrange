defmodule AxonnGen.Operations.Scoped do
  @moduledoc """
  `<App>Web.Operations` of an application people sign in to: each `run/3`
  clause acts for the `<App>Web.Who` that sent it, as the visitor, the
  account or the organization member its entity's scope names, and leaves
  what a role may do to the resource's policies (`design/FR-336`,
  `design/FR-337`, `design/FR-338`).
  """

  @doc "The whole module for `operations`, each carrying its entity's `scope` and `follows`."
  def source(web, operations) do
    [
      header(web, operations),
      "  @operations " <> list(operations) <> "\n",
      AxonnGen.Operations.body(),
      Enum.map_join(operations, &(clause(&1) <> "\n")),
      "  def run(_unknown, _params, _who), do: outcome({:error, :unknown_operation})\n",
      helpers(operations),
      footer()
    ]
    |> Enum.join()
  end

  defp list([]), do: "[]"

  defp list(operations),
    do:
      "[\n" <>
        Enum.map_join(operations, ",\n", &("    " <> AxonnGen.Operations.entry(&1))) <> "\n  ]"

  @doc "The `run/3` clause of one operation."
  def clause(%{scope: scope} = operation) when scope in ["account", "organization"] do
    as = if scope == "account", do: "as_person", else: "as_member"
    resource = inspect(operation.resource)
    inputs = AxonnGen.Operations.sent(operation)

    case operation.kind do
      :create ->
        """
          def run(:#{operation.slug}, params, who) do
            #{as}(who, fn scope ->
              with {:ok, input} <- input(params, #{resource}, #{inputs}, :create, {:scope, scope}) do
                #{resource}
                |> Ash.Changeset.for_create(:#{operation.slug}, input, scope)
                |> Ash.create()
                |> outcome()
              end
            end)
          end
        """

      :update ->
        """
          def run(:#{operation.slug}, params, who) do
            #{as}(who, fn scope ->
              case owned(#{resource}, params["id"], scope) do
                nil ->
                  {:refused, [@not_yours]}

                record ->
                  with {:ok, input} <- input(params, #{resource}, #{inputs}, :update, {:scope, scope}) do
                    record
                    |> Ash.Changeset.for_update(:#{operation.slug}, input, scope)
                    |> Ash.update()
                    |> outcome()
                  end
              end
            end)
          end
        """

      :delete ->
        """
          def run(:#{operation.slug}, params, who) do
            #{as}(who, fn scope ->
              case owned(#{resource}, params["id"], scope) do
                nil -> {:refused, [@not_yours]}
                record -> record |> Ash.destroy([action: :#{operation.slug}] ++ scope) |> outcome()
              end
            end)
          end
        """
    end
  end

  def clause(%{kind: :create} = operation) do
    """
      def run(:#{operation.slug}, params, who) do
        adopt(#{inspect(operation.resource)}, %{visitor_id: who.visitor_id, user_id: user_id(who)})

        with {:ok, input} <-
               input(params, #{inspect(operation.resource)}, #{AxonnGen.Operations.sent(operation)}, :create, {:owners, owners(who)}) do
          #{inspect(operation.resource)}
          |> Ash.Changeset.for_create(:create, input)
          |> Ash.Changeset.force_change_attribute(:visitor_id, who.visitor_id)
    #{follows(operation)}      |> Ash.create()
          |> outcome()
        end
      end
    """
  end

  def clause(%{kind: :update} = operation) do
    """
      def run(:#{operation.slug}, params, who) do
        owner = %{visitor_id: who.visitor_id, user_id: user_id(who)}

        case visitors(#{inspect(operation.resource)}, adopted(#{inspect(operation.resource)}, params["id"], owner), who) do
          nil ->
            {:refused, [@not_yours]}

          record ->
            with {:ok, input} <-
                   input(params, #{inspect(operation.resource)}, #{AxonnGen.Operations.sent(operation)}, :update, {:owners, owners(who)}) do
              record
              |> Ash.Changeset.for_update(:update, input)
              |> Ash.update()
              |> outcome()
            end
        end
      end
    """
  end

  def clause(%{kind: :delete} = operation) do
    """
      def run(:#{operation.slug}, params, who) do
        owner = %{visitor_id: who.visitor_id, user_id: user_id(who)}

        case visitors(#{inspect(operation.resource)}, adopted(#{inspect(operation.resource)}, params["id"], owner), who) do
          nil -> {:refused, [@not_yours]}
          record -> record |> Ash.destroy() |> outcome()
        end
      end
    """
  end

  defp follows(%{follows: "account"}),
    do: "      |> Ash.Changeset.force_change_attribute(:user_id, user_id(who))\n"

  defp follows(_operation), do: ""

  defp header(web, operations) do
    scoped? = Enum.any?(operations, &(&1.scope in ["account", "organization"]))
    changes? = Enum.any?(operations, &(&1.kind != :create))

    """
    defmodule #{inspect(web)}.Operations do
      @moduledoc \"\"\"
      The operations a person submits, each acting for the `#{inspect(web)}.Who`
      that sent it: as its visitor, its account or its organization, as the
      entity's scope says. What a role may do is the resource's policies'
      answer. A refusal is a list of sentences; the framework's own text goes
      to the log.
      \"\"\"

      require Logger
    #{if changes?, do: ~s(\n  @not_yours "That record is not yours to change."), else: ""}
      @not_allowed "You are not allowed to do that."
    #{if scoped?, do: ~s(  @sign_in "Sign in to do that."\n), else: ""}  @failed "This could not be saved. Please try again."
    """
  end

  defp helpers(operations) do
    scopes = MapSet.new(operations, &{&1.scope, &1.kind})
    has? = fn scope -> Enum.any?(operations, &(&1.scope == scope)) end

    visitor? =
      Enum.any?(operations, &(&1.scope not in ["account", "organization"] and &1.kind != :create))

    visitors? = Enum.any?(operations, &(&1.scope not in ["account", "organization"]))

    follows? = Enum.any?(operations, &(&1[:follows] == "account"))

    owned? =
      Enum.any?(scopes, fn {scope, kind} ->
        scope in ["account", "organization"] and kind != :create
      end)

    [
      if(has?.("account"), do: as_person(), else: ""),
      if(has?.("organization"), do: as_member(), else: ""),
      if(owned?, do: owned(), else: ""),
      if(visitor?, do: visitors() <> AxonnGen.Operations.adopted(), else: ""),
      if(visitors?, do: owners(), else: ""),
      if(follows? or visitors?, do: user_id(), else: "")
    ]
    |> Enum.join()
  end

  defp as_person do
    """

      defp as_person(%{user: %{} = user}, act), do: act.(actor: user)
      defp as_person(_who, _act), do: {:refused, [@sign_in]}
    """
  end

  defp as_member do
    """

      defp as_member(%{user: %{} = user, organization_id: organization}, act)
           when is_binary(organization),
           do: act.(actor: user, tenant: organization)

      defp as_member(_who, _act), do: {:refused, [@sign_in]}
    """
  end

  defp owned do
    """

      defp owned(resource, id, scope) when is_binary(id) do
        case Ash.get(resource, id, scope) do
          {:ok, record} -> record
          _not_theirs -> nil
        end
      end

      defp owned(_resource, _id, _scope), do: nil
    """
  end

  defp visitors do
    """

      defp visitors(resource, id, %{visitor_id: visitor} = who) when is_binary(id) do
        case Ash.get(resource, id) do
          {:ok, %{user_id: owner} = record} when is_binary(owner) ->
            if owner == user_id(who), do: record

          {:ok, %{visitor_id: ^visitor} = record} when is_binary(visitor) ->
            record

          _not_this_visitors ->
            nil
        end
      end

      defp visitors(_resource, _id, _who), do: nil
    """
  end

  defp owners do
    """

      defp owners(who), do: Enum.reject([who.visitor_id, user_id(who)], &is_nil/1)
    """
  end

  defp user_id do
    """

      defp user_id(%{user: %{id: id}}), do: id
      defp user_id(_who), do: nil
    """
  end

  defp footer do
    """

      defp outcome(:ok), do: :ok
      defp outcome({:ok, _record}), do: :ok
      defp outcome({:error, %Ash.Error.Forbidden{errors: errors}}), do: {:refused, explained(errors)}
      defp outcome({:error, error}), do: {:refused, messages(error)}

      defp explained(errors) do
        case for(%{explain: said} when is_binary(said) <- List.wrap(errors), do: said) do
          [] -> [@not_allowed]
          said -> Enum.uniq(said)
        end
      end

      defp messages(%{errors: errors} = error) when is_list(errors) and errors != [] do
        Logger.warning("operation refused: " <> Exception.message(error))
        errors |> Enum.map(&sentence/1) |> Enum.uniq()
      end

      defp messages(error) do
        Logger.warning("operation refused: " <> inspect(error))
        [@failed]
      end

      defp sentence(%{field: field} = error) when is_atom(field) and not is_nil(field),
        do: label(field) <> " " <> problem(error)

      defp sentence(%{fields: [field | _]} = error) when is_atom(field),
        do: label(field) <> " " <> problem(error)

      defp sentence(_error), do: @failed

      defp problem(%Ash.Error.Changes.Required{}), do: "is required."

      defp problem(%{message: message, vars: vars}) when is_binary(message) do
        Enum.reduce(List.wrap(vars), message, fn
          {key, value}, text when is_binary(value) or is_number(value) or is_atom(value) ->
            String.replace(text, "%{\#{key}}", to_string(value))

          _var, text ->
            text
        end) <> "."
      end

      defp problem(_error), do: "is not valid."

      defp label(field), do: field |> to_string() |> String.replace("_", " ") |> String.capitalize()
    end
    """
  end
end
