defmodule Axonn.Engine.Check do
  @moduledoc """
  What a product's verdict implements (`agents/FR-409`).

  `judge/2` answers one of three verdicts and nothing else. The engine records
  the answer and routes it; the check never says where the run goes next.

    * `carried/1` is what the next or repairing stage reads under the check's
      name; the default is the verdict's map form.
    * `recorded/1` is the events the check recorded before checks were
      declared, written beside its `:check_judged` event.
    * `failures/1` is what the run records when the verification bound is
      spent on this check's failure.
  """

  alias Axonn.Engine.Check.Context

  @type verdict :: {:passed, map()} | {:failed, term()} | {:not_run, term()}

  @callback judge(artifact :: term() | nil, Context.t()) :: verdict()
  @callback carried(verdict()) :: map()
  @callback recorded(verdict()) :: [{atom(), map()}]
  @callback failures(verdict()) :: [term()]

  @optional_callbacks carried: 1, recorded: 1, failures: 1
end
