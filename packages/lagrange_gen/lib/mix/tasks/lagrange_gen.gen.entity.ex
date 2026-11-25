if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeGen.Gen.Entity do
    use Boundary, classify_to: LagrangeGen
    @example "mix lagrange_gen.gen.entity Note body:string title:string:required"
    @moduledoc """
    Adds an entity to `<App>.Content`: an Ash resource stored in Postgres whose
    rows belong to the visitor who wrote them, its `list_*` and
    `list_*_for_visitor` functions, its migration and its test. A visitor
    sees the seeded rows until their first write copies them.

    In an app whose dependencies hold `lagrange_resource` and whose config names
    a product module (`examples_product:`), the resource declares its `verification`
    and gets a companion per action and its domain the kits' laws
    (`verification/FR-1254`).

    Each field is `name:type`, with `:required` when a row cannot be saved
    without it.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Adds an entity with visitor scoping, its migration and its test"

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{
        group: :lagrange_gen,
        example: @example,
        positional: [:entity, fields: [rest: true, optional: true]]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      name = LagrangeGen.camelize(igniter.args.positional.entity)
      fields = Enum.map(igniter.args.positional.fields, &field/1)
      resource = LagrangeGen.resource(igniter, name)
      domain = LagrangeGen.domain(igniter)
      table = LagrangeApp.Naming.table(name)
      {exists?, igniter} = Igniter.Project.Module.module_exists(igniter, resource)

      igniter
      |> then(fn igniter ->
        if exists?, do: igniter, else: create(igniter, resource, domain, fields)
      end)
      |> Ash.Resource.Igniter.add_new_attribute(resource, :visitor_id, """
      attribute :visitor_id, :string do
        allow_nil? true
        public? false
      end
      """)
      |> then(fn igniter -> if exists?, do: igniter, else: samples(igniter, resource) end)
      |> Ash.Resource.Igniter.add_new_action(resource, :for_visitor, """
      read :for_visitor do
        argument :visitor_id, :string, allow_nil?: false
        filter expr(is_nil(visitor_id) or visitor_id == ^arg(:visitor_id))
      end
      """)
      |> Ash.Domain.Igniter.add_new_code_interface(
        domain,
        resource,
        :"list_#{table}",
        "define :list_#{table}, action: :read"
      )
      |> Ash.Domain.Igniter.add_new_code_interface(
        domain,
        resource,
        :"list_#{table}_for_visitor",
        "define :list_#{table}_for_visitor, action: :for_visitor, args: [:visitor_id]"
      )
      |> LagrangeGen.Boundaries.ensure(domain)
      |> LagrangeGen.create_once(
        "test/#{LagrangeGen.app(igniter)}/content/#{Macro.underscore(name)}_test.exs",
        test(igniter, resource, table, fields)
      )
      |> then(fn igniter ->
        if not exists? and LagrangeGen.Verified.verified?(igniter),
          do: LagrangeGen.Verified.ensure(igniter, domain, resource, fields),
          else: igniter
      end)
      |> LagrangeGen.Samples.ensure()
      |> LagrangeGen.codegen("add_#{Macro.underscore(name)}")
    end

    defp samples(igniter, resource) do
      igniter
      |> Ash.Resource.Igniter.add_new_attribute(
        resource,
        :sample_of,
        LagrangeGen.Resources.sample_of(%{})
      )
      |> Ash.Resource.Igniter.add_new_action(
        resource,
        :for_visitor,
        LagrangeGen.Resources.for_visitor(%{})
      )
    end

    defp create(igniter, resource, domain, fields) do
      attributes =
        Enum.map(fields, fn {field, type, required?} ->
          "#{field}:#{type}:public" <> if(required?, do: ":required", else: "")
        end)

      Igniter.compose_task(
        igniter,
        "ash.gen.resource",
        [
          inspect(resource),
          "--domain",
          inspect(domain),
          "--default-actions",
          "read,destroy,create,update",
          "--uuid-primary-key",
          "id",
          "--timestamps",
          "--extend",
          "postgres"
        ] ++ Enum.flat_map(attributes, &["--attribute", &1]) ++ ["--yes"]
      )
    end

    defp field(spec) do
      case String.split(spec, ":") do
        [name, type] -> {name, type, false}
        [name, type, "required"] -> {name, type, true}
        _other -> Mix.raise("A field is name:type or name:type:required, not #{inspect(spec)}")
      end
    end

    defp test(igniter, resource, table, fields) do
      domain = inspect(LagrangeGen.domain(igniter))
      data_case = inspect(Module.concat(LagrangeGen.prefix(igniter), DataCase))
      alias = resource |> Module.split() |> List.last()

      values =
        Enum.map_join(fields, ", ", fn {field, type, _required?} ->
          "#{field}: #{LagrangeGen.sample(type)}"
        end)

      """
      defmodule #{inspect(resource)}Test do
        use #{data_case}, async: true

        alias #{inspect(resource)}

        test "a visitor sees the seeded #{table} until they own one, then only their own" do
          seeded = seed!(#{alias}, %{#{values}})
          {:ok, before} = #{domain}.list_#{table}_for_visitor("visitor-a")
          assert Enum.map(before, & &1.id) == [seeded.id]

          own = seed!(#{alias}, %{#{values}#{if values == "", do: "", else: ", "}visitor_id: "visitor-a"})
          other = seed!(#{alias}, %{#{values}#{if values == "", do: "", else: ", "}visitor_id: "visitor-b"})

          {:ok, visible} = #{domain}.list_#{table}_for_visitor("visitor-a")
          assert Enum.map(visible, & &1.id) == [own.id]
          refute other.id in Enum.map(visible, & &1.id)
        end
      end
      """
    end
  end
end
