if Mix.env() == :test do
  defmodule Lagrange.Examples.Flows do
    @moduledoc """
    What the examples kit reaches a flow engine through, so that it runs in
    a product with no engine (`verification/FR-1233`). A package above names
    its implementation in its application env as `examples_flows:`; with
    none, every subject is a resource action and an `at:` field cannot pin a
    clock.
    """
    @moduledoc tier: :extension

    @doc "Whether `module` is a flow, so a companion's subject is one of its steps."
    @callback flow?(module()) :: boolean()
    @doc "Runs step `name` of `flow` for `example` on the `built` state; the step's result."
    @callback run_step(module(), atom(), map(), map()) :: term()
    @doc "Drives `flow` through the example's `steps` and asserts its end state."
    @callback run_steps(module(), map(), map()) :: :ok
    @doc "Pins the flow engine's clock at `at`."
    @callback pin(DateTime.t()) :: :ok
    @doc "`generator` with only the draws step `name`'s `requires` accepts."
    @callback inputs(module(), atom(), StreamData.t(term())) :: StreamData.t(term())
    @doc "Why a companion of `flow` (and step `name`, or nil) does not cover its paths."
    @callback problems(module(), atom() | nil, [map()]) :: [String.t()]
    @doc "Checks the test's database out, as `tags` ask."
    @callback sandbox(map()) :: term()

    @doc "The flow engine's implementation, or nil."
    @spec impl() :: module() | nil
    def impl, do: List.first(Lagrange.Config.gathered(:examples_flows))

    @doc "Whether `module` is a flow of the engine."
    @spec flow?(module()) :: boolean()
    def flow?(module) do
      case impl() do
        nil -> false
        flows -> flows.flow?(module)
      end
    end

    @doc "The engine's implementation; raises naming `what` needs it when there is none."
    @spec impl!(String.t()) :: module()
    def impl!(what) do
      impl() ||
        raise ArgumentError,
              "#{what} needs a flow engine: no loaded application names `examples_flows`"
    end
  end
end
