defmodule Lagrange.Engine.Test.BoundFlows do
  @moduledoc """
  Two flows whose one step never passes its `:never` check, so each spends
  its verification bound (`engine/FR-561`): `Park` declares
  `on_bound: :park`, `Fail` keeps the default.
  """

  @doc false
  def output(input), do: {:ok, %{"summary" => input["objective"] || "", "tries" => true}}
end

defmodule Lagrange.Engine.Test.BoundFlows.Never do
  @moduledoc "Fails every attempt, with the same verdict each time (`engine/FR-561`)."
  @behaviour Lagrange.Engine.Check

  @impl true
  def judge(_artifact, _context), do: {:failed, %{"said" => "still wrong"}}
end

defmodule Lagrange.Engine.Test.BoundFlows.ParkTries do
  @moduledoc "Tries the instruction for the parking flow (`engine/FR-561/S1`)."
  use Lagrange.Engine.Roles.Base, role: :park_tries

  @impl true
  def job, do: "bound: try the instruction"

  @impl true
  def reads, do: ["objective"]

  @impl true
  def plan(input, _context), do: Lagrange.Engine.Test.EchoRoles.plan(input)

  @impl true
  def self_check(_plan, _input, _context), do: {:ok, :passed, %{"checked" => "nothing to check"}}

  @impl true
  def execute(_plan, input, _context), do: Lagrange.Engine.Test.BoundFlows.output(input)
end

defmodule Lagrange.Engine.Test.BoundFlows.FailTries do
  @moduledoc "Tries the instruction for the default flow (`engine/FR-561/S2`)."
  use Lagrange.Engine.Roles.Base, role: :fail_tries

  @impl true
  def job, do: "bound: try the instruction"

  @impl true
  def reads, do: ["objective"]

  @impl true
  def plan(input, _context), do: Lagrange.Engine.Test.EchoRoles.plan(input)

  @impl true
  def self_check(_plan, _input, _context), do: {:ok, :passed, %{"checked" => "nothing to check"}}

  @impl true
  def execute(_plan, input, _context), do: Lagrange.Engine.Test.BoundFlows.output(input)
end

defmodule Lagrange.Engine.Test.BoundFlows.Park do
  @moduledoc "A step that never passes, parked when its bound is spent (`engine/FR-561/S1`)."
  use Lagrange.Engine.Flow

  pipeline_name(:bound_park)
  on_bound(:park)

  roles do
    role(:park_tries,
      module: Lagrange.Engine.Test.BoundFlows.ParkTries,
      label: "Trying until parked",
      description: "Tries the instruction."
    )
  end

  checks do
    check(:never, judges: :run, implementation: Lagrange.Engine.Test.BoundFlows.Never)
  end

  pipeline do
    stage(:park_tries, next: :complete, after: [:never])
  end

  routes do
    route(:bound_park, start: :park_tries)
  end
end

defmodule Lagrange.Engine.Test.BoundFlows.Fail do
  @moduledoc "A step that never passes, failed when its bound is spent (`engine/FR-561/S2`)."
  use Lagrange.Engine.Flow

  pipeline_name(:bound_fail)

  roles do
    role(:fail_tries,
      module: Lagrange.Engine.Test.BoundFlows.FailTries,
      label: "Trying until it fails",
      description: "Tries the instruction."
    )
  end

  checks do
    check(:never, judges: :run, implementation: Lagrange.Engine.Test.BoundFlows.Never)
  end

  pipeline do
    stage(:fail_tries, next: :complete, after: [:never])
  end

  routes do
    route(:bound_fail, start: :fail_tries)
  end
end
