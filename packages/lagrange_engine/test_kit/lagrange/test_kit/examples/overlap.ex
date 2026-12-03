if Mix.env() == :test do
  defmodule Lagrange.Examples.Overlap do
    @moduledoc """
    The overlap registry: a test's keys are its `subject` tag or its
    `scenario` tag (one or a list). Tests of one module may share a key;
    no key belongs to two modules (`verification/FR-010`). A `pending` test
    holds no key: it waits on its change's open task.
    """
    use Boundary, top_level?: true
    @moduledoc tier: :internal

    @type test_ref :: {module(), atom()}

    @doc "Every key held by tests of more than one of `modules`, with those tests."
    @spec duplicates([module()]) :: [{String.t(), [test_ref()]}]
    def duplicates(modules) do
      modules
      |> tests()
      |> Enum.reject(fn {key, _ref} -> is_nil(key) end)
      |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
      |> Enum.filter(fn {_key, refs} -> refs |> Enum.uniq_by(&elem(&1, 0)) |> length() > 1 end)
      |> Enum.sort()
    end

    @doc "The tests of `modules` with no key."
    @spec unkeyed([module()]) :: [test_ref()]
    def unkeyed(modules) do
      for {nil, ref} <- tests(modules), do: ref
    end

    defp tests(modules) do
      for module <- modules,
          %ExUnit.Test{} = test <- module.__ex_unit__().tests,
          !test.tags[:pending],
          key <- keys(test.tags) do
        {key, {module, test.name}}
      end
    end

    defp keys(tags) do
      case List.wrap(tags[:subject] || tags[:scenario]) do
        [] -> [nil]
        keys -> keys
      end
    end
  end
end
