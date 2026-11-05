if Mix.env() == :test do
  defmodule Lagrange.Engine.Test.GeneratorRows do
    @moduledoc """
    Stores a fixture row through its resource's own action, with every input
    the action accepts pinned (`testing/FR-005`).
    """
    @moduledoc tier: :public

    @fixture_keys [:scope, :actor, :authorize?, :project, :environment, :artifact]

    @doc """
    Builds and stores a row of `resource` through `action`. `inputs` may hold
    fixture keys; `changeset` gives `actor:`, `scope:` or `authorize?:`.
    """
    def build(resource, action, inputs, changeset) do
      changeset_opts =
        changeset
        |> Map.take([:actor, :scope, :authorize?])
        |> Enum.reject(fn {_key, value} -> is_nil(value) end)

      resource
      |> Ash.Generator.changeset_generator(
        action,
        [overrides: pinned_inputs(resource, action, Map.drop(inputs, @fixture_keys))] ++
          changeset_opts
      )
      |> Ash.Generator.generate()
    end

    defp pinned_inputs(resource, action_name, given) do
      action = Ash.Resource.Info.action(resource, action_name)

      accepted =
        for name <- Map.get(action, :accept, []) do
          attribute = Ash.Resource.Info.attribute(resource, name)
          {name, default_of(attribute.default)}
        end

      arguments = for argument <- action.arguments, argument.public?, do: {argument.name, nil}
      inputs = accepted |> Enum.concat(arguments) |> Map.new()

      case Map.keys(given) -- Map.keys(inputs) do
        [] ->
          Map.merge(inputs, given)

        [input | _] ->
          raise Ash.Error.to_error_class(
                  Ash.Error.Invalid.NoSuchInput.exception(
                    resource: resource,
                    action: action_name,
                    input: input,
                    inputs: inputs |> Map.keys() |> Enum.map(&to_string/1)
                  )
                )
      end
    end

    defp default_of(fun) when is_function(fun, 0), do: fun.()

    defp default_of({module, function, args}) when is_atom(module),
      do: apply(module, function, args)

    defp default_of(value), do: value

    @doc "Puts `key` read from `row` unless `inputs` has it or `row` is nil."
    def put_new_from(inputs, _key, nil, _read), do: inputs

    def put_new_from(inputs, key, row, read),
      do: Map.put_new_lazy(inputs, key, fn -> read.(row) end)

    @doc false
    def sha, do: 20 |> :crypto.strong_rand_bytes() |> Base.encode16(case: :lower)

    def unique, do: System.unique_integer([:positive])
  end
end
