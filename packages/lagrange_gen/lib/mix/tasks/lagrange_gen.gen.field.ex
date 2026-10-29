if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeGen.Gen.Field do
    use Boundary, classify_to: LagrangeGen
    @example "mix lagrange_gen.gen.field Task priority:integer"
    @moduledoc """
    Adds a field to an entity of `<App>.Content`, with its migration and a test
    that the entity's create and update accept it. `:required` makes a row
    unsaveable without it.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Adds a field to an entity, with its migration and its test"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{
        group: :lagrange_gen,
        example: @example,
        positional: [:entity, :field]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      name = LagrangeGen.camelize(igniter.args.positional.entity)
      resource = LagrangeGen.resource(igniter, name)

      {field, type, required?} =
        case String.split(igniter.args.positional.field, ":") do
          [field, type] -> {LagrangeGen.identifier!(field), type, false}
          [field, type, "required"] -> {LagrangeGen.identifier!(field), type, true}
          _other -> Mix.raise("A field is name:type or name:type:required")
        end

      igniter
      |> Ash.Resource.Igniter.add_new_attribute(resource, String.to_atom(field), """
      attribute :#{field}, :#{type} do
        allow_nil? #{not required?}
        public? true
      end
      """)
      |> LagrangeGen.create_once(
        "test/#{LagrangeGen.app(igniter)}/content/#{Macro.underscore(name)}_#{field}_test.exs",
        """
        defmodule #{inspect(resource)}#{LagrangeGen.camelize(field)}Test do
          use #{inspect(Module.concat(LagrangeGen.prefix(igniter), DataCase))}, async: true

          test "creating and updating a #{LagrangeGen.humanize(Macro.underscore(name)) |> String.downcase()} accept #{field}" do
            value = #{LagrangeGen.sample(type)}

            changeset = Ash.Changeset.for_create(#{inspect(resource)}, :create, %{#{field}: value})
            assert Ash.Changeset.get_attribute(changeset, :#{field}) == value

            changeset =
              #{inspect(resource)}
              |> struct()
              |> Ash.Changeset.for_update(:update, %{#{field}: value})

            assert Ash.Changeset.get_attribute(changeset, :#{field}) == value
          end
        end
        """
      )
      |> LagrangeGen.codegen("add_#{Macro.underscore(name)}_#{field}")
    end
  end
end
