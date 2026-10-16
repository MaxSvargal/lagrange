defmodule Axonn.Engine.Flow.Step do
  @moduledoc """
  A flow's declared step (`agents/FR-461`), and the behaviour a `run:`
  module implements. A step returns `{:ok, map}`, `{:retry, reason}` or
  `{:error, reason}`; `compensate/2` receives the step's recorded result.
  """

  @model_options [
    :subjects,
    :grants,
    :measured_by,
    :judges,
    :escalates_to,
    :draft_keys,
    :continues_plan,
    :prompt_sections,
    :suggests_profile,
    :droughts
  ]

  defstruct [
              :name,
              :kind,
              :role,
              :pass,
              :executor,
              :run,
              :compensate,
              :next,
              :over,
              :until,
              :on,
              :deadline,
              :on_deadline,
              :when,
              :else,
              :flow,
              :requires,
              :ensures,
              :invariant,
              :outcomes,
              :untested,
              :label,
              :description,
              :__spark_metadata__,
              shared?: false,
              pure: false,
              attempts: 3,
              every: 60_000,
              max_concurrency: 4,
              parent: :cancel,
              steps: []
            ] ++ Enum.map(@model_options, &{&1, nil})

  @type kind :: :step | :map | :wait | :branch | :flow
  @type result :: {:ok, map()} | {:retry, term()} | {:error, term()}
  @type t :: %__MODULE__{}

  @callback run(state :: map(), context :: Axonn.Engine.Flow.Context.t()) :: result()
  @callback compensate(result :: map(), context :: Axonn.Engine.Flow.Context.t()) ::
              :ok | result()
  @callback version() :: term()

  @optional_callbacks compensate: 2, version: 0

  @doc "The options that belong to the model executor."
  @spec model_options() :: [atom()]
  def model_options, do: @model_options
end
