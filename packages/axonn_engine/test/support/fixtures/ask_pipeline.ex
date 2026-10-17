defmodule Axonn.Engine.Test.AskPipeline do
  @moduledoc """
  A pipeline whose gate declares what it asks (`agents/FR-454`,
  `agents/FR-455`): `draft` parks on `:review`, then `polish`, then
  `publish`. `draft` is shared with `ReusePipeline`'s. Registered in
  `config/test.exs` only.
  """
  use Axonn.Engine.Pipeline.Dsl

  alias Axonn.Engine.Test.AskRoles

  pipeline_name(:ask)

  roles do
    role(:draft,
      module: Axonn.Engine.Test.CountingModel,
      shared?: true,
      label: "Drafting",
      description: "Drafts the instruction without calling a model."
    )

    role(:polish,
      module: AskRoles.Polish,
      label: "Polishing",
      description: "Polishes the draft without calling a model."
    )

    role(:publish,
      module: AskRoles.Publish,
      label: "Publishing",
      description: "Publishes the draft without calling a model."
    )
  end

  pipeline do
    stage(:draft, next: {:role, :polish}, gate: :review)
    stage(:polish, next: {:role, :publish})
    stage(:publish, next: :complete)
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
      action(:approve, label: "Publish it", style: :primary)
      action(:skip_polish, label: "Publish as drafted", effect: {:skip_to, :publish})
      action(:redo, label: "Draft again", inputs: [], effect: {:reruns, :draft})
      action(:discard, label: "Discard", style: :danger, inputs: [], effect: :cancel)
    end
  end
end

defmodule Axonn.Engine.Test.AskRoles do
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

defmodule Axonn.Engine.Test.AskRoles.Polish do
  @moduledoc "Polishes the run's instruction (`agents/FR-454`)."
  use Axonn.Engine.Roles.Base, role: :polish

  @impl true
  def job, do: "ask: polish the draft"

  @impl true
  def reads, do: []

  @impl true
  def plan(input, _context), do: Axonn.Engine.Test.EchoRoles.plan(input)

  @impl true
  def self_check(_plan, _input, _context), do: {:ok, :passed, %{"checked" => "nothing to check"}}

  @impl true
  def execute(_plan, input, _context), do: Axonn.Engine.Test.EchoRoles.output(input)
end

defmodule Axonn.Engine.Test.AskRoles.Publish do
  @moduledoc "Publishes the run's instruction (`agents/FR-454`)."
  use Axonn.Engine.Roles.Base, role: :publish

  @impl true
  def job, do: "ask: publish the draft"

  @impl true
  def reads, do: []

  @impl true
  def plan(input, _context), do: Axonn.Engine.Test.EchoRoles.plan(input)

  @impl true
  def self_check(_plan, _input, _context), do: {:ok, :passed, %{"checked" => "nothing to check"}}

  @impl true
  def execute(_plan, input, _context), do: Axonn.Engine.Test.EchoRoles.output(input)
end
