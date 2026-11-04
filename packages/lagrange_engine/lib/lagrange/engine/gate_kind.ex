defmodule Lagrange.Engine.GateKind do
  @moduledoc """
  The closed set of decisions a run can stop for, and the words each one is
  said in (`agents/a-gate-names-its-decision`).

  The shape `Lagrange.Engine.TerminalCause` has: a closed set the database
  enforces, with the words a person reads beside each value.

  ⚠️ A `Wording` clause that discards the payload naming the kind renders every
  gate as *"Waiting for a decision"*: it compiles, and a stopped run and a
  design waiting to be chosen read the same.

  ## The label IS the sentence

  Unlike `TerminalCause`, where the label is a fragment the transcript puts in
  parentheses, a gate's label is the whole row: it is what the transcript says
  when the gate opens. So it is written in the second person and addressed to
  whoever the run is waiting on -- "Waiting for you to choose a design", not
  "Design selection pending". A gate exists to ask somebody something, and a
  sentence that describes the system's own state asks nobody anything.

  The kinds are declared: a product's in its pipeline's `gates` section, the
  engine's own in `Lagrange.Engine.Declaration` (`agents/FR-392`).

  ⚠️ Every value needs a label and no two may be equal; both are asserted, so a kind
  added without words fails the build instead of falling through to a default.
  """
  @moduledoc tier: :public
  use Lagrange.Engine.Vocabulary, read: :gate_values
end
