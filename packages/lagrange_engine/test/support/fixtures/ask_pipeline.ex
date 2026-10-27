defmodule Lagrange.Engine.Test.AskPipeline do
  @moduledoc """
  A pipeline whose gate declares what it asks (`engine/FR-454`,
  `engine/FR-455`): `draft` parks on `:review`, then `polish`, then
  `hand_over`. `draft` is shared with `ReusePipeline`'s. Registered in
  `config/test.exs` only.
  """
  use Lagrange.Engine.Pipeline.Dsl

  alias Lagrange.Engine.Test.AskRoles

  pipeline_name(:ask)

  roles do
    role(:draft,
      module: Lagrange.Engine.Test.CountingModel,
      shared?: true,
      label: "Drafting",
      description: "Drafts the instruction without calling a model."
    )

    role(:polish,
      module: AskRoles.Polish,
      label: "Polishing",
      description: "Polishes the draft without calling a model."
    )

    role(:hand_over,
      module: AskRoles.HandOver,
      label: "Handing over",
      description: "Hands the draft over without calling a model."
    )
  end

  pipeline do
    stage(:draft, next: {:role, :polish}, gate: :review)
    stage(:polish, next: {:role, :hand_over})
    stage(:hand_over, next: :complete)
  end

  routes do
    route(:ask, start: :draft)
  end

  gates do
    gate :review do
      label("Waiting for you to review the draft")
      description("The draft is written and waits for a person before it is polished.")
      as(:modal)
      input(:copies, :integer, constraints: [min: 1, max: 5], default: 1, label: "Copies")

      input(:note, :string,
        constraints: [max_length: 40],
        optional?: true,
        default: {AskRoles, :note},
        label: "Note"
      )

      choose(:tone, from: {AskRoles, :tones}, label: "Tone")
      action(:approve, label: "Hand it over", style: :primary)
      action(:skip_polish, label: "Hand over as drafted", effect: {:skip_to, :hand_over})
      action(:redo, label: "Draft again", inputs: [], effect: {:reruns, :draft})
      action(:discard, label: "Discard", style: :danger, inputs: [], effect: :cancel)
    end
  end
end

defmodule Lagrange.Engine.Test.AskRoles do
  @moduledoc "The ask pipeline's defaults and options, read from the run."

  @doc false
  def note(run), do: run.instruction

  @doc false
  def tones(_run),
    do: [
      %{id: "plain", label: "Plain", preview: nil},
      %{id: "loud", label: "Loud", preview: nil}
    ]
end

defmodule Lagrange.Engine.Test.AskRoles.Polish do
  @moduledoc "Polishes the run's instruction (`engine/FR-454`)."
  use Lagrange.Engine.Roles.Base, role: :polish

  @impl true
  def job, do: "ask: polish the draft"

  @impl true
  def reads, do: []

  @impl true
  def plan(input, _context), do: Lagrange.Engine.Test.EchoRoles.plan(input)

  @impl true
  def self_check(_plan, _input, _context), do: {:ok, :passed, %{"checked" => "nothing to check"}}

  @impl true
  def execute(_plan, input, _context), do: Lagrange.Engine.Test.EchoRoles.output(input)
end

defmodule Lagrange.Engine.Test.AskRoles.HandOver do
  @moduledoc "Hands the run's instruction over (`engine/FR-454`)."
  use Lagrange.Engine.Roles.Base, role: :hand_over

  @impl true
  def job, do: "ask: hand the draft over"

  @impl true
  def reads, do: []

  @impl true
  def plan(input, _context), do: Lagrange.Engine.Test.EchoRoles.plan(input)

  @impl true
  def self_check(_plan, _input, _context), do: {:ok, :passed, %{"checked" => "nothing to check"}}

  @impl true
  def execute(_plan, input, _context), do: Lagrange.Engine.Test.EchoRoles.output(input)
end
