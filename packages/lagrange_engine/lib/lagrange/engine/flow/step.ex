defmodule Lagrange.Engine.Flow.Step do
  @moduledoc """
  A flow's declared step (`agents/FR-461`), and the behaviour a `run:`
  module implements. A step returns `{:ok, map}`, `{:retry, reason}`,
  `{:error, reason}` or `{:submitted, job_ref}` for a provider job it waits on
  (`agents/FR-480`); `compensate/2` receives the step's recorded result.
  `estimate/2` is the cost reserved before the step runs, `status/2` polls a
  submitted job and `cancel/2` withdraws it.
  """
  @moduledoc tier: :extension

  @model_options for option <- Lagrange.Engine.RoleOptions.model(), do: option.name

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
              :ask,
              :inputs,
              :variants,
              :max,
              :queue,
              :joins_at,
              :__spark_metadata__,
              detached: false,
              forwards: [],
              shared?: false,
              was: [],
              pure: false,
              attempts: 3,
              every: 60_000,
              max_concurrency: 4,
              parent: :cancel,
              steps: []
            ] ++ Enum.map(@model_options, &{&1, nil})

  @type kind :: :step | :map | :wait | :branch | :flow
  @type result :: {:ok, map()} | {:retry, term()} | {:error, term()} | {:submitted, String.t()}
  @type status :: :pending | {:done, map(), Decimal.t() | nil} | {:error, term()}
  @type t :: %__MODULE__{}

  @callback run(state :: map(), context :: Lagrange.Engine.Flow.Context.t()) :: result()
  @callback compensate(result :: map(), context :: Lagrange.Engine.Flow.Context.t()) ::
              :ok | result()
  @callback version() :: term()
  @callback estimate(state :: map(), context :: Lagrange.Engine.Flow.Context.t()) :: Decimal.t()
  @callback status(job_ref :: String.t(), context :: Lagrange.Engine.Flow.Context.t()) :: status()
  @callback cancel(job_ref :: String.t(), context :: Lagrange.Engine.Flow.Context.t()) :: :ok

  @optional_callbacks compensate: 2, version: 0, estimate: 2, status: 2, cancel: 2

  @doc "The options that belong to the model executor."
  @spec model_options() :: [atom()]
  def model_options, do: @model_options
end
