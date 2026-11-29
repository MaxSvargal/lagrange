defmodule Lagrange.Engine.Test.ProofPipeline do
  @moduledoc """
  A pipeline whose `coder` records a `:build` that its blocking `:proof`
  check judges after it (`engine/FR-612`): a pass hands off to `verifier`, a
  failure sends the run back to `coder`.
  """
  use Lagrange.Engine.Flow

  alias Lagrange.Engine.Test.ProofRoles

  pipeline_name(:proof_probe)

  roles do
    role(:coder,
      module: ProofRoles.Coder,
      label: "Coding",
      description: "Builds the instruction."
    )

    role(:verifier,
      module: ProofRoles.Verifier,
      label: "Verifying",
      description: "Verifies the build."
    )
  end

  artifacts do
    artifact :build do
      label("Build")
      stored(:inline)
      extract({ProofRoles, :build})
    end
  end

  checks do
    check(:proof, judges: :build, implementation: ProofRoles.Proof)
  end

  pipeline do
    stage(:coder, next: {:role, :verifier}, produces: [:build], after: [:proof])
    stage(:verifier, next: :complete)
  end

  routes do
    route(:proof_probe, start: :coder)
  end
end

defmodule Lagrange.Engine.Test.ProofRoles do
  @moduledoc "The proof probe's roles and check: no model call, the instruction is the build."

  @doc false
  def plan(input), do: {:ok, %{"steps" => [], "objective" => input["objective"]}}

  @doc false
  def output(input), do: {:ok, %{"summary" => input["objective"] || "", "built" => true}}

  @doc false
  def build(_run, stage), do: {:ok, %{"built" => (stage.output || %{})["built"] == true}}
end

defmodule Lagrange.Engine.Test.ProofRoles.Proof do
  @moduledoc "Passes a `:build` that says it was built; without one it was not run."
  @behaviour Lagrange.Engine.Check

  @impl true
  def judge(%{content: %{"built" => true}}, _context), do: {:passed, %{"failures" => 0}}
  def judge(%{}, _context), do: {:failed, %{"failures" => 1}}
  def judge(nil, _context), do: {:not_run, :no_build}
end

defmodule Lagrange.Engine.Test.ProofRoles.Coder do
  @moduledoc "Builds the run's instruction."
  use Lagrange.Engine.Roles.Base, role: :coder

  @impl true
  def job, do: "proof probe: build the instruction"

  @impl true
  def reads, do: ["objective"]

  @impl true
  def plan(input, _context), do: Lagrange.Engine.Test.ProofRoles.plan(input)

  @impl true
  def self_check(_plan, _input, _context), do: {:ok, :passed, %{"checked" => "nothing to check"}}

  @impl true
  def execute(_plan, input, _context), do: Lagrange.Engine.Test.ProofRoles.output(input)
end

defmodule Lagrange.Engine.Test.ProofRoles.Verifier do
  @moduledoc "Verifies the build."
  use Lagrange.Engine.Roles.Base, role: :verifier

  @impl true
  def job, do: "proof probe: verify the build"

  @impl true
  def reads, do: ["objective"]

  @impl true
  def plan(input, _context), do: Lagrange.Engine.Test.ProofRoles.plan(input)

  @impl true
  def self_check(_plan, _input, _context), do: {:ok, :passed, %{"checked" => "nothing to check"}}

  @impl true
  def execute(_plan, input, _context), do: Lagrange.Engine.Test.ProofRoles.output(input)
end
