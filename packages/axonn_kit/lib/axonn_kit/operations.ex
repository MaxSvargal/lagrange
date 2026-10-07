defmodule AxonnKit.Operations do
  @moduledoc """
  `<App>Web.Operations`: one `run/3` clause per operation, each acting for
  the visitor whose session sent it and answering `:ok` or
  `{:refused, sentences}`.
  """

  def ensure(igniter) do
    path = AxonnKit.web_dir(igniter) <> "/operations.ex"
    AxonnKit.create_once(igniter, path, module(AxonnKit.web(igniter)))
  end

  def add(igniter, %{slug: slug} = operation) do
    path = AxonnKit.web_dir(igniter) <> "/operations.ex"

    igniter
    |> AxonnKit.insert(
      path,
      ~s("#{slug}" =>),
      ~r/@operations %\{\s*\}/,
      ~s(@operations %{"#{slug}" => :#{slug}})
    )
    |> AxonnKit.insert(
      path,
      ~s("#{slug}" =>),
      "@operations %{",
      ~s(@operations %{"#{slug}" => :#{slug}, )
    )
    |> AxonnKit.insert(
      path,
      "def run(:#{slug},",
      "  defp outcome(:ok)",
      run(operation) <> "\n  defp outcome(:ok)"
    )
    |> scoped(path, operation)
  end

  defp scoped(igniter, _path, %{kind: :create}), do: igniter

  defp scoped(igniter, path, _operation) do
    igniter
    |> AxonnKit.insert(
      path,
      ~r/^  @not_yours /m,
      "  require Logger\n",
      ~s(  require Logger\n\n  @not_yours "That record is not yours to change."\n)
    )
    |> AxonnKit.insert(path, "defp scoped(", "  defp outcome(:ok)", """
      defp scoped(resource, id, visitor) when is_binary(id) and is_binary(visitor) do
        case Ash.get(resource, id) do
          {:ok, %{visitor_id: ^visitor} = record} -> record
          _not_this_visitors -> nil
        end
      end

      defp scoped(_resource, _id, _visitor), do: nil

      defp outcome(:ok)\
    """)
  end

  defp run(%{kind: :create} = operation) do
    """
      def run(:#{operation.slug}, params, visitor) do
        #{inspect(operation.resource)}
        |> Ash.Changeset.for_create(:create, Map.take(params, #{inspect(operation.inputs)}))
        |> Ash.Changeset.force_change_attribute(:visitor_id, visitor)
        |> Ash.create()
        |> outcome()
      end
    """
  end

  defp run(%{kind: :update} = operation) do
    """
      def run(:#{operation.slug}, params, visitor) do
        case scoped(#{inspect(operation.resource)}, params["id"], visitor) do
          nil ->
            {:refused, [@not_yours]}

          record ->
            record
            |> Ash.Changeset.for_update(:update, Map.take(params, #{inspect(operation.inputs)}))
            |> Ash.update()
            |> outcome()
        end
      end
    """
  end

  defp run(%{kind: :delete} = operation) do
    """
      def run(:#{operation.slug}, params, visitor) do
        case scoped(#{inspect(operation.resource)}, params["id"], visitor) do
          nil -> {:refused, [@not_yours]}
          record -> record |> Ash.destroy() |> outcome()
        end
      end
    """
  end

  defp module(web) do
    """
    defmodule #{inspect(web)}.Operations do
      @moduledoc \"\"\"
      The operations a visitor submits, each acting for the visitor whose
      session sent it. A refusal is a list of sentences naming the fields; the
      framework's own text goes to the log.
      \"\"\"

      require Logger

      @failed "This could not be saved. Please try again."
      @operations %{}
      @kept 500

      def operation(name), do: Map.fetch(@operations, name)

      def values(params) do
        for {name, value} <- Map.drop(params, ["_csrf_token", "_page", "id"]),
            is_binary(value),
            into: %{},
            do: {name, String.slice(value, 0, @kept)}
      end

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
