if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.AxonnGen.Gen.Relation do
    use Boundary, classify_to: AxonnGen
    @example "mix axonn_gen.gen.relation Task note --belongs-to Note"
    @moduledoc """
    Relates two entities of `<App>.Content`. `--belongs-to Note` gives the
    entity a `note` and a `note_id` its forms can set. `--has-many Note` gives
    it the `notes` that belong to it, and gives `Note` the other side. Writes
    the migration and a test.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Relates two entities, with the migration and a test"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{
        group: :axonn_gen,
        example: @example,
        positional: [:entity, :name],
        schema: [belongs_to: :string, has_many: :string]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      entity = AxonnGen.camelize(igniter.args.positional.entity)
      name = igniter.args.positional.name
      resource = AxonnGen.resource(igniter, entity)
      options = igniter.args.options

      case {options[:belongs_to], options[:has_many]} do
        {destination, nil} when is_binary(destination) ->
          belongs_to(
            igniter,
            resource,
            entity,
            name,
            AxonnGen.resource(igniter, AxonnGen.camelize(destination))
          )

        {nil, destination} when is_binary(destination) ->
          destination_resource = AxonnGen.resource(igniter, AxonnGen.camelize(destination))
          back = Macro.underscore(entity)

          igniter
          |> Ash.Resource.Igniter.add_new_relationship(resource, String.to_atom(name), """
          has_many :#{name}, #{inspect(destination_resource)} do
            public? true
          end
          """)
          |> belongs_to(destination_resource, AxonnGen.camelize(destination), back, resource)

        _neither ->
          Mix.raise("Name the other entity with --belongs-to or --has-many")
      end
      |> AxonnGen.codegen("relate_#{Macro.underscore(entity)}_#{name}")
    end

    defp belongs_to(igniter, resource, entity, name, destination) do
      igniter
      |> Ash.Resource.Igniter.add_new_relationship(resource, String.to_atom(name), """
      belongs_to :#{name}, #{inspect(destination)} do
        public? true
        attribute_public? true
        allow_nil? true
      end
      """)
      |> AxonnGen.create_once(
        "test/#{AxonnGen.app(igniter)}/content/#{Macro.underscore(entity)}_#{name}_test.exs",
        """
        defmodule #{inspect(resource)}#{AxonnGen.camelize(name)}Test do
          use #{inspect(Module.concat(AxonnGen.prefix(igniter), DataCase))}, async: true

          test "a #{String.downcase(AxonnGen.humanize(Macro.underscore(entity)))} belongs to a #{name} its forms can set" do
            relationship = Ash.Resource.Info.relationship(#{inspect(resource)}, :#{name})
            assert relationship.destination == #{inspect(destination)}

            id = Ash.UUID.generate()
            changeset = Ash.Changeset.for_create(#{inspect(resource)}, :create, %{#{name}_id: id})
            assert Ash.Changeset.get_attribute(changeset, :#{name}_id) == id
          end
        end
        """
      )
    end
  end
end
