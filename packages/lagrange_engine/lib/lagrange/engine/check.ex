defmodule Lagrange.Engine.Check do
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
    * `escalation/2` reads what the check carries on this failure beside what
      it carried to the repaired stage, and answers the trigger (`"at"`,
      `"words"`) that brings in the role the stage escalates to, or `nil`.
      The engine escalates once per run per `"at"`, and that round is not
      counted against the verification bound.
  """
  @moduledoc tier: :extension

  alias Lagrange.Engine.Check.Context
  alias Lagrange.Engine.Pipelines

  @type verdict :: {:passed, map()} | {:failed, term()} | {:not_run, term()}

  @callback judge(artifact :: term() | nil, Context.t()) :: verdict()
  @callback carried(verdict()) :: map()
  @callback recorded(verdict()) :: [{atom(), map()}]
  @callback failures(verdict()) :: [term()]
  @callback escalation(carried :: map() | nil, before :: map() | nil) :: map() | nil

  @optional_callbacks carried: 1, recorded: 1, failures: 1, escalation: 2

  @doc false
  @spec carried(module(), verdict()) :: map()
  def carried(module, {kind, report} = verdict) when kind in [:passed, :failed, :not_run] do
    Pipelines.call(module, :carried, [verdict], %{
      "verdict" => Atom.to_string(kind),
      "report" => jsonable(report)
    })
  end

  @doc false
  @spec recorded(module(), verdict()) :: [{atom(), map()}]
  def recorded(module, verdict), do: Pipelines.call(module, :recorded, [verdict], [])

  @doc false
  @spec failures(module(), verdict()) :: [term()]
  def failures(module, {_kind, report} = verdict),
    do: Pipelines.call(module, :failures, [verdict], [report])

  @doc false
  @spec escalation(module(), map() | nil, map() | nil) :: map() | nil
  def escalation(module, carried, before),
    do: Pipelines.call(module, :escalation, [carried, before], nil)

  @doc false
  @spec jsonable(term()) :: term()
  def jsonable(term)
      when is_map(term) or is_list(term) or is_binary(term) or is_number(term) or
             is_boolean(term) or is_nil(term),
      do: term

  def jsonable(term) when is_atom(term), do: Atom.to_string(term)
  def jsonable(term), do: inspect(term, limit: 20, printable_limit: 400)
end
