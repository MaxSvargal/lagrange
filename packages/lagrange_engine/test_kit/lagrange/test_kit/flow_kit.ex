if Mix.env() == :test and Code.ensure_loaded?(LagrangeTestKit.Kit) do
  defmodule Lagrange.Engine.Test.FlowKit do
    @moduledoc """
    The kit of a flow's own section (`testing/FR-1267`): its declared
    compensations (`verification/FR-1244`). A flow is no resource of a
    domain, so a product's test runs it with
    `Lagrange.Engine.Test.FlowLaws.assert_laws/2`.
    """
    @moduledoc tier: :internal

    @behaviour LagrangeTestKit.Kit

    alias Lagrange.Engine.Flow.Dsl.Extension
    alias Lagrange.Engine.Flow.Info
    alias Lagrange.Engine.Test.FlowLaws

    @impl true
    def extensions, do: [Extension]

    @impl true
    def verifiers(Extension), do: Extension.verifiers()

    @impl true
    def generators(Extension), do: [StreamData]

    @impl true
    def laws(Extension) do
      [
        %{
          key: :compensates,
          requirement: "verification/FR-1244",
          covers: [:compensates],
          mutant: "let the step's compensation leave its row in place",
          run: &FlowLaws.assert_laws/1
        }
      ]
    end

    @impl true
    def facts(flow), do: Enum.map(Info.compensates(flow), &{:compensates, &1.step})

    @impl true
    def custom(_flow), do: []

    @impl true
    def ceiling, do: "hand_lines.ceiling"
  end
end
