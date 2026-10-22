defmodule Axonn.Engine.Test.StartFlows.Bodies.Priced do
  @moduledoc "A step estimated at 10 as `brief_draft` and 5 as `brief_finish` (`agents/FR-484`)."
  @behaviour Axonn.Engine.Flow.Step

  @impl true
  def estimate(_state, context),
    do: Decimal.new(%{brief_draft: 10, brief_finish: 5}[context.step])

  @impl true
  def run(state, context), do: {:ok, %{"text" => "#{context.step} of #{state["input"]["topic"]}"}}
end

defmodule Axonn.Engine.Test.StartFlows.Brief do
  @moduledoc """
  A flow a person starts from a form: a duration from 5 to 60 and an
  optional topic, then a step of three variants and one more step
  (`agents/FR-482`, `agents/FR-484`).
  """
  use Axonn.Engine.Flow
  use Axonn.Engine.Test.AskFlows.Gates

  alias Axonn.Engine.Test.StartFlows.Bodies.Priced

  pipeline_name(:flow_start_brief)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  start_form do
    title("Make a reel")
    description("A short reel from a brief.")
    input(:duration, :integer, constraints: [min: 5, max: 60], label: "Duration")
    input(:topic, :string, optional?: true, label: "Topic")
  end

  flow do
    step(:brief_draft,
      run: Priced,
      variants: 3,
      ask: :step_pick,
      label: "Drafting",
      description: "Drafts three versions."
    )

    step(:brief_finish,
      run: Priced,
      label: "Finishing",
      description: "Finishes the chosen draft."
    )
  end
end
