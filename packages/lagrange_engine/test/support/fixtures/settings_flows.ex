defmodule Lagrange.Engine.Test.SettingsFlows do
  @moduledoc "Picks the approval route a run pinned (`engine/FR-552`, `engine/FR-553`)."

  @doc false
  def two_level?(_state, context), do: context.settings.route == :two_level
end

defmodule Lagrange.Engine.Test.SettingsFlows.Manager do
  @moduledoc "Who writes a company's settings in this fixture: any signed-in actor (`engine/FR-552`)."
  use Ash.Policy.SimpleCheck

  @impl true
  def describe(_opts), do: "the actor manages the company's settings"

  @impl true
  def match?(actor, _context, _opts), do: not is_nil(actor)
end

defmodule Lagrange.Engine.Test.SettingsFlows.Approval do
  @moduledoc """
  A request a person drafts, then approved once or in two levels as the
  company's `route` says (`engine/FR-552`, `engine/FR-553`).
  """
  use Lagrange.Engine.Flow
  use Lagrange.Engine.Test.AskFlows.Gates

  alias Lagrange.Engine.Test.AskFlows.Bodies.Write
  alias Lagrange.Engine.Test.Flows.Bodies.Mark

  pipeline_name(:settings_approval)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  settings do
    policy(Lagrange.Engine.Test.SettingsFlows.Manager)
    setting(:threshold, :decimal, default: 0, label: "Threshold")
    choice(:route, [:single, :two_level], default: :single, label: "Approval route")
  end

  flow do
    step(:drafting,
      run: Write,
      ask: :step_review,
      label: "Drafting the request",
      description: "Drafts the request a person reviews."
    )

    branch(:route_pick,
      when: [two_level: {Lagrange.Engine.Test.SettingsFlows, :two_level?}],
      else: :single,
      label: "Picking the approval route",
      description: "Sends the request down the route the company set."
    )

    step(:two_level,
      run: Mark,
      next: :complete,
      label: "Approving in two levels",
      description: "Two people approve the request."
    )

    step(:single,
      run: Mark,
      label: "Approving once",
      description: "One person approves the request."
    )
  end
end
