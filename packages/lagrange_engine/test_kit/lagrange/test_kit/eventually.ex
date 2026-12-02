if Mix.env() == :test do
  defmodule Lagrange.Test do
    @moduledoc "Waiting in a test without sleeping (`testing/FR-009`)."

    use Boundary, deps: [Lagrange.Engine], dirty_xrefs: [Lagrange.Engine.Clock.Fake]
    @moduledoc tier: :internal

    @budget_ms 2_000
    @step_ms 20

    @doc false
    @spec eventually((-> term()), keyword()) :: term()
    def eventually(fun, opts \\ []) when is_function(fun, 0) do
      budget = Keyword.get(opts, :budget_ms, @budget_ms)
      step = Keyword.get(opts, :step_ms, @step_ms)
      poll(fun, step, System.monotonic_time(:millisecond) + budget)
    end

    defp poll(fun, step, deadline) do
      case attempt(fun) do
        {:ok, value} ->
          value

        {:retry, last} ->
          if System.monotonic_time(:millisecond) >= deadline do
            give_up(last)
          else
            receive do
            after
              step -> poll(fun, step, deadline)
            end
          end
      end
    end

    defp attempt(fun) do
      case fun.() do
        falsy when falsy in [nil, false] -> {:retry, {:value, falsy}}
        value -> {:ok, value}
      end
    rescue
      error in [ExUnit.AssertionError] -> {:retry, {:raised, error, __STACKTRACE__}}
    end

    defp give_up({:raised, error, stacktrace}), do: reraise(error, stacktrace)

    defp give_up({:value, last}),
      do:
        raise(ExUnit.AssertionError,
          message: "eventually: still #{inspect(last)} when the budget ran out"
        )
  end
end
