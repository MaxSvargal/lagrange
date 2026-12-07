defmodule LagrangeGen.Verified do
  @moduledoc """
  The verification of a generated entity (`verification/FR-1254`): its
  `verification` section, the companion of each action and the laws of its
  domain. Only an app whose dependencies hold `lagrange_resource` and whose
  config names a product module (`verification/FR-1233`) gets it.
  """
  @moduledoc tier: :internal

  # Text the app is written with: the app holds the package, the generator does not.
  @extension "Lagrange.Resource.Verification"

  @type field :: {String.t(), String.t(), boolean()}

  if Code.ensure_loaded?(Igniter) do
    alias Igniter.Project.{Config, Deps}

    @doc "Whether the app runs derived examples: the package and a product module."
    @spec verified?(Igniter.t()) :: boolean()
    def verified?(igniter) do
      Deps.has_dep?(igniter, :lagrange_resource) and
        Enum.any?(["config.exs", "test.exs"], fn file ->
          Enum.any?([:lagrange_resource, :lagrange_kernel], fn app ->
            Config.configures_key?(igniter, file, app, [:examples_product])
          end)
        end)
    end

    @doc "`igniter` with the verification of `resource`, whose fields are `fields`."
    @spec ensure(Igniter.t(), module(), module(), [field()]) :: Igniter.t()
    def ensure(igniter, domain, resource, fields) do
      igniter
      |> Spark.Igniter.add_extension(resource, Ash.Resource, :extensions, extension())
      |> Igniter.Project.Module.find_and_update_module!(
        resource,
        &{:ok, Igniter.Code.Common.add_code(&1, section(fields))}
      )
      |> LagrangeGen.create_once(
        "test/" <> Macro.underscore(resource) <> "_examples_test.exs",
        companions(resource, fields)
      )
      |> LagrangeGen.create_once(
        "test/" <> Macro.underscore(domain) <> "_laws_test.exs",
        laws(domain)
      )
    end

    defp extension, do: Igniter.Project.Module.parse(@extension)
  end

  defp section(fields) do
    declared =
      Enum.map_join(actions(fields), "\n", fn {action, outcomes} ->
        "  outcomes(:#{action}, [#{Enum.map_join(outcomes, ", ", &outcome/1)}])"
      end)

    "verification do\n#{declared}\nend"
  end

  defp outcome(:ok), do: ":ok"
  defp outcome({:invalid, field}), do: "{:invalid, #{LagrangeGen.atom_source(field)}}"

  # A required field left out is a path of its own, as is a read for no visitor.
  defp actions(fields) do
    missing = for {field, _type, true} <- fields, do: {:invalid, field}

    [
      read: [:ok],
      create: [:ok | missing],
      update: [:ok | missing],
      destroy: [:ok],
      for_visitor: [:ok, {:invalid, "visitor_id"}]
    ]
  end

  defp companions(resource, fields) do
    # With no field an update writes nothing, so no example of it can miss its row.
    actions = if fields == [], do: Keyword.delete(actions(fields), :update), else: actions(fields)

    Enum.map_join(actions, "\n", fn {action, outcomes} ->
      rows =
        Enum.map_join(outcomes, "\n", fn outcome -> "    " <> row(action, outcome, fields) end)

      """
      defmodule #{inspect(resource)}.#{Macro.camelize(to_string(action))}ExamplesTest do
        use Lagrange.Examples, for: {#{inspect(resource)}, :#{action}}, async: true

        examples #{shared(action, resource, fields)} do
      #{rows}
        end
      end
      """
    end)
  end

  defp shared(:read, resource, fields), do: "given: #{given(resource, fields)}"
  defp shared(:create, _resource, fields), do: "input: #{input(fields)}"

  defp shared(:update, resource, fields),
    do: "given: #{given(resource, fields)}, on: :row, input: #{input(fields, &changed/1)}"

  defp shared(:destroy, resource, fields), do: "given: #{given(resource, fields)}, on: :row"
  defp shared(:for_visitor, _resource, _fields), do: ~s(input: %{visitor_id: "visitor-a"})

  defp given(resource, fields), do: "[row: {#{inspect(resource)}, #{input(fields)}}]"

  defp row(_action, :ok, _fields), do: ":answers -> :ok"

  defp row(:for_visitor, outcome, _fields),
    do: ":without_a_visitor, input: %{visitor_id: nil} -> #{outcome(outcome)}"

  defp row(_action, {:invalid, field} = outcome, fields),
    do:
      ":without_#{field}, input: #{input(fields, &LagrangeGen.sample/1, field)} -> #{outcome(outcome)}"

  defp input(fields, value \\ &LagrangeGen.sample/1, blank \\ nil) do
    values =
      Enum.map_join(fields, ", ", fn {field, type, _required?} ->
        "#{field}: " <>
          if(field == blank, do: "nil", else: value.(type))
      end)

    "%{#{values}}"
  end

  # A value of `type` that is not its sample: an update to the same value writes nothing.
  defp changed(type) do
    case LagrangeGen.sample(type) do
      "true" -> "false"
      ~s("Sample") -> ~s("Changed")
      sample -> String.replace(sample, "1", "2")
    end
  end

  defp laws(domain) do
    """
    defmodule #{inspect(domain)}LawsTest do
      use LagrangeTestKit.Laws, domains: [#{inspect(domain)}], async: true

      setup tags do
        Lagrange.Examples.Product.sandbox(nil, tags)
        :ok
      end
    end
    """
  end
end
