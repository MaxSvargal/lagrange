defmodule LagrangeGen.Operations do
  @moduledoc """
  `<App>Web.Operations`: one `run/3` clause per operation, each acting for
  the visitor whose session sent it and answering `:ok` or
  `{:refused, sentences}`, and `operations/0`, the list they are dispatched
  from (`agents/FR-315`).
  """

  @doc "The whole module for `operations`."
  def source(web, operations) do
    scoped? = Enum.any?(operations, &(&1.kind in [:update, :delete]))

    [
      header(web, scoped?),
      "  @operations " <> list(operations) <> "\n",
      body(),
      Enum.map_join(operations, &(clause(&1) <> "\n")),
      unknown(),
      if(scoped?, do: scoped() <> adopted(), else: ""),
      footer()
    ]
    |> Enum.join()
  end

  @doc "One operation as an entry of `operations/0`, as source."
  def entry(operation) do
    "%{slug: :#{operation.slug}, entity: #{inspect(operation.resource)}, " <>
      "kind: :#{operation.kind}, inputs: #{inspect(operation.inputs)}, " <>
      "files: #{inspect(Map.get(operation, :files, []))}}"
  end

  defp list([]), do: "[]"

  defp list(operations),
    do: "[\n" <> Enum.map_join(operations, ",\n", &("    " <> entry(&1))) <> "\n  ]"

  @doc "The `run/3` clause of one operation."
  def clause(%{kind: :create} = operation) do
    """
      def run(:#{operation.slug}, params, visitor) do
        adopt(#{inspect(operation.resource)}, %{visitor_id: visitor})

        with {:ok, input} <-
               input(params, #{inspect(operation.resource)}, inputs(:#{operation.slug}), :create, {:owners, [visitor]}) do
          #{inspect(operation.resource)}
          |> Ash.Changeset.for_create(:create, input)
          |> Ash.Changeset.force_change_attribute(:visitor_id, visitor)
          |> Ash.create()
          |> outcome()
        end
      end
    """
  end

  def clause(%{kind: :update} = operation) do
    """
      def run(:#{operation.slug}, params, visitor) do
        id = adopted(#{inspect(operation.resource)}, params["id"], %{visitor_id: visitor})

        case scoped(#{inspect(operation.resource)}, id, visitor) do
          nil ->
            {:refused, [@not_yours]}

          record ->
            with {:ok, input} <-
                   input(params, #{inspect(operation.resource)}, inputs(:#{operation.slug}), :update, {:owners, [visitor]}) do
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
      def run(:#{operation.slug}, params, visitor) do
        id = adopted(#{inspect(operation.resource)}, params["id"], %{visitor_id: visitor})

        case scoped(#{inspect(operation.resource)}, id, visitor) do
          nil -> {:refused, [@not_yours]}
          record -> record |> Ash.destroy() |> outcome()
        end
      end
    """
  end

  if Code.ensure_loaded?(Igniter) do
    def ensure(igniter) do
      path = LagrangeGen.web_dir(igniter) <> "/operations.ex"
      LagrangeGen.create_once(igniter, path, source(LagrangeGen.web(igniter), []))
    end

    def add(igniter, %{slug: slug} = operation) do
      path = LagrangeGen.web_dir(igniter) <> "/operations.ex"

      igniter
      |> LagrangeGen.insert(path, "slug: :#{slug},", ~r/@operations \[(\n?)/, fn
        _match, "" -> "@operations [\n    #{entry(operation)}\n  "
        _match, _newline -> "@operations [\n    #{entry(operation)},\n"
      end)
      |> LagrangeGen.insert(
        path,
        "defp input(",
        ~r/^  def run\(/m,
        &(reading() <> inputs() <> &1)
      )
      |> LagrangeGen.insert(path, "defp inputs(", ~r/^  defp input\(/m, &(inputs() <> &1))
      |> LagrangeGen.insert(path, "defp adopt(", ~r/^  def run\(/m, &(samples() <> &1))
      |> LagrangeGen.insert(
        path,
        "def run(:#{slug},",
        ~r/^  def run\(_unknown, |^  defp outcome\(:ok\)/m,
        &(clause(operation) <> "\n" <> &1)
      )
      |> scoped(path, operation)
    end

    defp scoped(igniter, _path, %{kind: :create}), do: igniter

    defp scoped(igniter, path, _operation) do
      igniter
      |> LagrangeGen.insert(
        path,
        ~r/^  @not_yours /m,
        "  require Logger\n",
        "  require Logger\n" <> not_yours()
      )
      |> LagrangeGen.insert(
        path,
        "defp scoped(",
        "  defp outcome(:ok)",
        String.trim_leading(scoped(), "\n") <> "\n  defp outcome(:ok)"
      )
      |> LagrangeGen.insert(
        path,
        "defp adopted(",
        "  defp outcome(:ok)",
        String.trim_leading(adopted(), "\n") <> "\n  defp outcome(:ok)"
      )
    end
  end

  defp unknown,
    do: "  def run(_unknown, _params, _visitor), do: outcome({:error, :unknown_operation})\n"

  defp not_yours, do: ~s|\n  @not_yours "That record is not yours to change."\n|

  defp header(web, scoped?) do
    """
    defmodule #{inspect(web)}.Operations do
      @moduledoc \"\"\"
      The operations a visitor submits, each acting for the visitor whose
      session sent it. A refusal is a list of sentences naming the fields; the
      framework's own text goes to the log.
      \"\"\"

      require Logger
    #{if scoped?, do: String.trim_trailing(not_yours(), "\n"), else: ""}
      @failed "This could not be saved. Please try again."
    """
  end

  @doc "What every `<App>Web.Operations` carries besides its clauses: the list, `submit/3`, and the reading of a browser's submission."
  def body, do: listing() <> reading() <> inputs() <> kept() <> samples()

  defp listing do
    """
      @kept 500

      def operations, do: @operations

      def operation(name) do
        case Enum.find(@operations, &(Atom.to_string(&1.slug) == name)) do
          %{slug: slug} -> {:ok, slug}
          nil -> :error
        end
      end

    """
  end

  defp reading do
    """
      @carried ~w(_csrf_token _page _return _method _target id value)

      def submit(operation, params, who) do
        run(operation, params, who)
      rescue
        error ->
          Logger.error("operation failed: " <> Exception.format(:error, error, __STACKTRACE__))
          {:refused, [@failed]}
      end

      defp input(params, resource, inputs, kind, reach) do
        params = flat(params)
        ignored(params, inputs)

        input =
          for name <- inputs, {:ok, value} <- [given(params, name, resource, kind)], into: %{} do
            {name, value}
          end

        case unreachable(resource, input, reach) do
          [] -> {:ok, input}
          sentences -> {:refused, sentences}
        end
      end

      defp flat(params) do
        Enum.reduce(params, params, fn
          {name, %{} = nested}, flat when not is_struct(nested) ->
            flat |> Map.delete(name) |> then(&Map.merge(nested, &1))

          _value, flat ->
            flat
        end)
      end

      defp ignored(params, inputs) do
        case Enum.reject(
               Map.keys(params) -- (inputs ++ @carried),
               &String.starts_with?(&1, "_unused_")
             ) do
          [] -> :ok
          names -> Logger.warning("operation ignored: " <> Enum.join(names, ", "))
        end
      end

      defp given(params, name, resource, kind) do
        related = String.replace_suffix(name, "_id", "")

        value =
          case params do
            %{^name => value} -> value
            %{^related => value} when related != name and is_binary(value) -> value
            _absent -> :absent
          end

        case {value, boolean?(resource, name)} do
          {:absent, true} when kind == :create -> {:ok, false}
          {:absent, _boolean} -> :absent
          {"", _boolean} -> {:ok, nil}
          {"on", true} -> {:ok, true}
          {[_ | _] = values, _boolean} -> {:ok, Enum.reject(values, &(&1 == ""))}
          {value, _boolean} -> {:ok, value}
        end
      end

      defp boolean?(resource, name) do
        Enum.any?(
          Ash.Resource.Info.attributes(resource),
          &(Atom.to_string(&1.name) == name and &1.type == Ash.Type.Boolean)
        )
      end

      defp unreachable(resource, input, reach) do
        for %{type: :belongs_to, source_attribute: key, destination: destination, name: name} <-
              Ash.Resource.Info.relationships(resource),
            id <- [input[Atom.to_string(key)]],
            is_binary(id),
            not reach?(destination, id, reach),
            do: label(name) <> " was not found."
      end

      defp reach?(resource, id, {:scope, scope}), do: match?({:ok, _}, Ash.get(resource, id, scope))

      defp reach?(resource, id, {:owners, owners}) do
        case Ash.get(resource, id) do
          {:ok, record} ->
            case for(
                   key <- [:visitor_id, :user_id],
                   owner <- [Map.get(record, key)],
                   owner,
                   do: owner
                 ) do
              [] -> true
              owned -> Enum.any?(owned, &(&1 in owners))
            end

          _missing ->
            false
        end
      end

    """
  end

  defp samples do
    """
      defp adopt(resource, owner) do
        owner =
          for {key, value} <- owner,
              value != nil,
              Ash.Resource.Info.attribute(resource, key),
              into: %{},
              do: {key, value}

        if Ash.Resource.Info.attribute(resource, :sample_of) && owner != %{} &&
             not owns?(resource, owner) do
          for sample <-
                resource
                |> Ash.Query.new()
                |> Ash.Query.do_filter(visitor_id: [is_nil: true])
                |> Ash.read!() do
            Ash.Seed.seed!(resource, copied(resource, sample, owner))
          end
        end

        :ok
      end

      defp owns?(resource, owner) do
        Enum.any?(owner, fn {key, value} ->
          resource |> Ash.Query.new() |> Ash.Query.do_filter([{key, value}]) |> Ash.exists?()
        end)
      end

      defp copied(resource, sample, owner) do
        for %{name: name, primary_key?: false} <- Ash.Resource.Info.attributes(resource),
            name not in [:visitor_id, :user_id, :sample_of, :inserted_at, :updated_at],
            into: Map.put(owner, :sample_of, sample.id),
            do: {name, Map.get(sample, name)}
      end

    """
  end

  @doc "The id a write naming a sample applies to: the visitor's copy of it, needed by an update or a delete."
  def adopted do
    """

      defp adopted(resource, id, %{visitor_id: visitor} = owner) do
        adopt(resource, owner)

        with true <- is_binary(id) and is_binary(visitor),
             true <- Ash.Resource.Info.attribute(resource, :sample_of) != nil,
             {:ok, %{visitor_id: nil}} <- Ash.get(resource, id),
             [copy | _] <-
               resource
               |> Ash.Query.new()
               |> Ash.Query.do_filter(sample_of: id, visitor_id: visitor)
               |> Ash.read!() do
          copy.id
        else
          _not_a_sample -> id
        end
      end
    """
  end

  defp inputs do
    """
      defp inputs(slug) do
        operation = Enum.find(@operations, &(&1.slug == slug))
        operation.inputs ++ Map.get(operation, :files, [])
      end

    """
  end

  defp kept do
    """
      def values(params) do
        for {name, value} <- Map.drop(flat(params), @carried),
            kept <- [kept(value)],
            kept != nil,
            into: %{},
            do: {name, kept}
      end

      defp kept(value) when is_binary(value), do: String.slice(value, 0, @kept)
      defp kept([_ | _] = values), do: values |> Enum.filter(&is_binary/1) |> Enum.map(&kept/1)
      defp kept(_value), do: nil

    """
  end

  defp scoped do
    """

      defp scoped(resource, id, visitor) when is_binary(id) and is_binary(visitor) do
        case Ash.get(resource, id) do
          {:ok, %{visitor_id: ^visitor} = record} -> record
          _not_this_visitors -> nil
        end
      end

      defp scoped(_resource, _id, _visitor), do: nil
    """
  end

  defp footer do
    """

      defp outcome(:ok), do: :ok
      defp outcome({:ok, _record}), do: :ok
      defp outcome({:error, error}), do: {:refused, messages(error)}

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
