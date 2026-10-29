defmodule Lagrange.Engine.Test.AskFlows.Bodies.Ideas do
  @moduledoc "The ideas a map of asking steps runs over (`agents/FR-476`)."
  @behaviour Lagrange.Engine.Flow.Step

  @impl true
  def run(state, _context), do: {:ok, %{"ideas" => state["input"]["ideas"]}}
end

defmodule Lagrange.Engine.Test.AskFlows.Bodies.Write do
  @moduledoc "Writes a text from the run's input, or its item, and reports each call (`agents/FR-477`)."
  @behaviour Lagrange.Engine.Flow.Step

  @impl true
  def run(state, context) do
    input = state["input"] || %{}
    Lagrange.Engine.Test.Flows.Trace.hit(context.step, state["item"] || input)

    {:ok,
     %{
       "text" => "#{context.step} of #{state["item"] || input["topic"]}",
       "topic" => input["topic"],
       "seed" => input["seed"]
     }}
  end
end

defmodule Lagrange.Engine.Test.AskFlows.Bodies.Collect do
  @moduledoc "Collects the texts the step before it produced (`agents/FR-476`, `agents/FR-479`)."
  @behaviour Lagrange.Engine.Flow.Step

  @impl true
  def run(state, context) do
    seen =
      case state[to_string(context.step) |> source()] do
        results when is_list(results) -> Enum.map(results, & &1["text"])
        %{} = one -> one
        nil -> nil
      end

    Lagrange.Engine.Test.Flows.Trace.hit(context.step, seen)
    {:ok, %{"seen" => seen}}
  end

  defp source("collect"), do: "scripts"
  defp source("use_cover"), do: "cover"
end

defmodule Lagrange.Engine.Test.AskFlows.Bodies.Priced do
  @moduledoc "Reads the step before it, at a cost estimated before it runs (`agents/FR-478`)."
  @behaviour Lagrange.Engine.Flow.Step

  @impl true
  def estimate(_state, _context), do: Decimal.new("0.10")

  @impl true
  def run(state, context) do
    from = %{chain_b: "chain_a", chain_c: "chain_b", chain_d: "chain_a"}[context.step]
    Lagrange.Engine.Test.Flows.Trace.hit(context.step, state[from])
    {:ok, %{"text" => "#{context.step} of #{state[from]["text"]}"}}
  end
end

defmodule Lagrange.Engine.Test.AskFlows.Bodies.Job do
  @moduledoc """
  Submits a provider job and reports its status from the test's process
  dictionary of jobs (`agents/FR-480`).
  """
  @behaviour Lagrange.Engine.Flow.Step

  @impl true
  def estimate(_state, _context), do: Decimal.new("0.50")

  @impl true
  def run(_state, context) do
    Lagrange.Engine.Test.Flows.Trace.hit(context.step, :submit)
    {:submitted, "j1"}
  end

  @impl true
  def status(job_ref, context) do
    Lagrange.Engine.Test.Flows.Trace.hit(context.step, {:status, job_ref})

    case :persistent_term.get({__MODULE__, job_ref}, :pending) do
      :pending -> :pending
      {:done, result, cost} -> {:done, result, cost}
    end
  end

  @impl true
  def cancel(job_ref, context) do
    Lagrange.Engine.Test.Flows.Trace.hit(context.step, {:cancel, job_ref})
    :ok
  end
end

defmodule Lagrange.Engine.Test.AskFlows.Gates do
  @moduledoc "The gate every asking fixture flow declares (`agents/FR-476`–`FR-479`)."

  defmacro __using__(_opts) do
    quote do
      gates do
        gate :step_review do
          shared?(true)
          label("Waiting for you to review the step")
          description("The step finished and waits for a person.")
          input(:seed, :integer, optional?: true, label: "Seed")
          input(:topic, :string, optional?: true, label: "Topic")
          input(:text, :string, optional?: true, label: "Text")
          choose(:rollback_to, from: :upstream, optional?: true, label: "Back to")
          action(:approve, label: "Approve", style: :primary, inputs: [])
          action(:edit, label: "Edit", inputs: [:text], effect: {:replace, :text})
          action(:regenerate, label: "Regenerate", inputs: [:seed], effect: {:rerun, [:seed]})
          action(:retopic, label: "New topic", inputs: [:topic], effect: {:rerun, [:topic]})
          action(:skip, label: "Skip", inputs: [], effect: :skip)
          action(:back, label: "Go back", inputs: [:rollback_to], effect: :rollback)
        end

        gate :step_pick do
          shared?(true)
          label("Waiting for you to pick a variant")
          description("The variants are ready and wait for a person to keep one.")
          choose(:variant, from: :variants, label: "Variant")
          action(:approve, label: "Keep it", style: :primary)
        end
      end
    end
  end
end

defmodule Lagrange.Engine.Test.AskFlows.Scripts do
  @moduledoc "A map whose step asks per item, then a join (`agents/FR-476/S1`)."
  use Lagrange.Engine.Flow
  use Lagrange.Engine.Test.AskFlows.Gates

  alias Lagrange.Engine.Test.AskFlows.Bodies, as: B

  pipeline_name(:flow_ask_scripts)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:ideas, run: B.Ideas, label: "Listing ideas", description: "Reads the ideas.")

    map :scripts do
      over({:ideas, "ideas"})
      label("Scripting each idea")
      description("Writes a script per idea and asks about each.")

      step(:script,
        run: B.Write,
        ask: :step_review,
        label: "Scripting",
        description: "Writes one script."
      )
    end

    step(:collect, run: B.Collect, label: "Collecting", description: "Collects the scripts.")
  end
end

defmodule Lagrange.Engine.Test.AskFlows.Write do
  @moduledoc "One step that asks, then one that does not (`agents/FR-477`, `engine/FR-481`)."
  use Lagrange.Engine.Flow
  use Lagrange.Engine.Test.AskFlows.Gates

  alias Lagrange.Engine.Test.AskFlows.Bodies, as: B

  pipeline_name(:flow_ask_write)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:write,
      run: B.Write,
      ask: :step_review,
      label: "Writing",
      description: "Writes the text."
    )

    step(:post, run: B.Write, label: "Posting", description: "Posts the text.")
  end
end

defmodule Lagrange.Engine.Test.AskFlows.Chain do
  @moduledoc "a → b → c, and d reading a only, every step but d asking (`agents/FR-478`)."
  use Lagrange.Engine.Flow
  use Lagrange.Engine.Test.AskFlows.Gates

  alias Lagrange.Engine.Test.AskFlows.Bodies, as: B

  pipeline_name(:flow_ask_chain)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:chain_a, run: B.Write, ask: :step_review, label: "A", description: "Writes a.")

    step(:chain_b,
      run: B.Priced,
      ask: :step_review,
      inputs: [:chain_a],
      label: "B",
      description: "Reads a."
    )

    step(:chain_c,
      run: B.Priced,
      ask: :step_review,
      inputs: [:chain_b],
      label: "C",
      description: "Reads b."
    )

    step(:chain_d, run: B.Priced, inputs: [:chain_a], label: "D", description: "Reads a only.")
  end
end

defmodule Lagrange.Engine.Test.AskFlows.Variants do
  @moduledoc "A step offering three variants, then a step reading the chosen one (`agents/FR-479`)."
  use Lagrange.Engine.Flow
  use Lagrange.Engine.Test.AskFlows.Gates

  alias Lagrange.Engine.Test.AskFlows.Bodies, as: B

  pipeline_name(:flow_ask_variants)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:cover,
      run: B.Write,
      variants: 3,
      ask: :step_pick,
      label: "Drawing covers",
      description: "Draws three covers to pick from."
    )

    step(:use_cover,
      run: B.Collect,
      label: "Using the cover",
      description: "Reads the chosen cover."
    )
  end
end

defmodule Lagrange.Engine.Test.AskFlows.Jobs do
  @moduledoc "A step that submits a provider job, then one that reads it (`agents/FR-480`)."
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.AskFlows.Bodies, as: B

  pipeline_name(:flow_ask_jobs)
  conversation(false)
  capacity(holds_tenant_slot?: false)

  flow do
    step(:render_job,
      run: B.Job,
      every: 1_000,
      deadline: 10_000,
      label: "Awaiting render",
      description: "Waits for the provider's render."
    )

    step(:after_job, run: B.Write, label: "After", description: "Runs once the render is in.")
  end
end
