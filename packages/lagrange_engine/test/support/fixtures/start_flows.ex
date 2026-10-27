defmodule Lagrange.Engine.Test.StartFlows.Bodies.Priced do
  @moduledoc "A step estimated at 10 credits as `reel_draft` and 5 as `reel_finish` (`agents/FR-484`)."
  @behaviour Lagrange.Engine.Flow.Step

  @impl true
  def estimate(_state, context),
    do:
      Decimal.mult(
        %{reel_draft: 10, reel_finish: 5}[context.step],
        Lagrange.Engine.Meter.usd_per_credit()
      )

  @impl true
  def run(state, context), do: {:ok, %{"text" => "#{context.step} of #{state["input"]["topic"]}"}}
end

defmodule Lagrange.Engine.Test.StartFlows.Bodies.Post do
  @moduledoc "Posts the file the cut before it holds (`agents/FR-483`)."
  @behaviour Lagrange.Engine.Flow.Step

  @impl true
  def run(state, _context), do: {:ok, %{"posted" => state["clip_cut"]["file"]}}
end

defmodule Lagrange.Engine.Test.StartFlows.Reel do
  @moduledoc """
  A flow a person starts from a form: a duration from 5 to 60 and an
  optional topic, then a step of three variants and one more step
  (`agents/FR-482`, `agents/FR-484`).
  """
  use Lagrange.Engine.Flow
  use Lagrange.Engine.Test.AskFlows.Gates

  alias Lagrange.Engine.Test.StartFlows.Bodies.Priced

  pipeline_name(:flow_start_reel)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  start_form do
    title("Make a reel")
    description("A short reel on a topic.")
    input(:duration, :integer, constraints: [min: 5, max: 60], label: "Duration")
    input(:topic, :string, optional?: true, label: "Topic")
  end

  flow do
    step(:reel_draft,
      run: Priced,
      variants: 3,
      ask: :step_pick,
      label: "Drafting versions",
      description: "Drafts three versions."
    )

    step(:reel_finish,
      run: Priced,
      label: "Finishing",
      description: "Finishes the chosen draft."
    )
  end
end

defmodule Lagrange.Engine.Test.StartFlows.Clip do
  @moduledoc """
  A flow started from an uploaded video, whose cut a person can replace
  with a file of their own (`agents/FR-483`).
  """
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.AskFlows.Bodies.Write
  alias Lagrange.Engine.Test.StartFlows.Bodies.Post

  pipeline_name(:flow_start_clip)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  start_form do
    title("Cut a clip")
    description("A clip cut from a video.")

    input(:clip, Lagrange.Assets.Upload,
      constraints: [accept: ["video/*"], max_bytes: 1_000_000],
      label: "Video"
    )
  end

  gates do
    gate :clip_review do
      label("Waiting for you to review the cut")
      description("The cut is ready and waits for a person.")
      input(:file, Lagrange.Assets.Upload, constraints: [accept: ["video/*"]], label: "File")
      action(:approve, label: "Approve", style: :primary, inputs: [])
      action(:swap, label: "Use my file", inputs: [:file], effect: {:replace, :file})
    end
  end

  flow do
    step(:clip_cut,
      run: Write,
      ask: :clip_review,
      label: "Cutting",
      description: "Cuts the clip."
    )

    step(:clip_post,
      run: Post,
      inputs: [:clip_cut],
      label: "Sharing",
      description: "Posts the cut."
    )
  end
end
