defmodule Lagrange.Engine.Lifecycle do
  @moduledoc """
  What a product does when the engine pauses, resumes, ends, expires or forks a run
  (`agents/FR-392`), declared as its pipeline's `lifecycle module`. Every
  callback is optional, and an absent one does nothing.

  `run` is the engine's run row, `gate` its gate row and `scope` the
  person's tenant scope.
  """
  @moduledoc tier: :extension

  alias Lagrange.Engine.Pipelines
  @doc "Parks the product's own work for a run the person stopped."
  @callback on_pause(run_id :: String.t(), opts :: keyword()) ::
              {:ok, term()} | {:error, term()}

  @doc """
  The items of the product's parked work for a run, each a map or struct
  with an `:id` a sentence can be addressed to. The engine resumes each one.
  """
  @callback paused_items(run_id :: String.t(), opts :: keyword()) ::
              {:ok, [%{required(:id) => term(), optional(atom()) => term()}]} | {:error, term()}

  @doc "Lets one parked item go on, with its own instruction or `nil`."
  @callback resume_item(item :: term(), instruction :: String.t() | nil, opts :: keyword()) ::
              {:ok, term()} | {:error, term()}

  @doc "`:ok` when a sentence about item `target` can reach the parked work, or why not."
  @callback pausable(run_id :: String.t(), target :: term(), opts :: keyword()) ::
              :ok | {:error, term()}

  @doc """
  The input a stage resumed by a person's gate `decision` starts with: the
  engine's `input`, with what the product lifts out of the decision.
  """
  @callback resumed_input(input :: map(), run :: struct(), decision :: map()) :: map()

  @doc "Ends the product's work for a run being torn down."
  @callback on_run_ended(run :: struct(), opts :: keyword()) :: :ok | {:error, term()}

  @doc "Told after the commit that a run's gate expired."
  @callback on_decision_expired(gate :: struct()) :: term()

  @doc """
  Queues the start of a brief held behind a run that ended, inside the
  ending's transaction.
  """
  @callback queue_held_brief(thread_id :: String.t(), tenant_id :: String.t()) ::
              {:ok, term()} | {:error, term()}

  @doc "Starts a run for a brief held while its conversation was busy."
  @callback start_held_brief(thread_id :: String.t(), scope :: struct()) ::
              {:ok, term()} | {:error, term()}

  @doc "Sends a held brief now, ending the run it waited on."
  @callback send_held_brief_now(
              scope :: struct(),
              thread_id :: String.t(),
              message_id :: String.t(),
              run_id :: String.t(),
              opts :: keyword()
            ) :: term()

  @doc """
  Links the product's rows of `source_run_id` to `successor_run_id`, the run
  a fork carries its question into, inside the fork's transaction
  (`agents/FR-444`). The source's rows stay where they are.
  """
  @callback on_fork(
              source_run_id :: String.t(),
              successor_run_id :: String.t(),
              opts :: keyword()
            ) ::
              :ok | {:error, term()}

  @optional_callbacks on_pause: 2,
                      on_fork: 3,
                      paused_items: 2,
                      resume_item: 3,
                      pausable: 3,
                      resumed_input: 3,
                      on_run_ended: 2,
                      on_decision_expired: 1,
                      queue_held_brief: 2,
                      start_held_brief: 2,
                      send_held_brief_now: 5
  @doc false
  @spec on_pause(module() | nil, String.t(), keyword()) :: {:ok, list()} | {:error, term()}
  def on_pause(seam, run_id, opts), do: Pipelines.call(seam, :on_pause, [run_id, opts], {:ok, []})

  @doc false
  @spec on_fork(module() | nil, String.t(), String.t(), keyword()) :: :ok | {:error, term()}
  def on_fork(seam, source_run_id, successor_run_id, opts),
    do: Pipelines.call(seam, :on_fork, [source_run_id, successor_run_id, opts], :ok)

  @doc false
  @spec paused_items(module() | nil, String.t(), keyword()) :: {:ok, list()} | {:error, term()}
  def paused_items(seam, run_id, opts),
    do: Pipelines.call(seam, :paused_items, [run_id, opts], {:ok, []})

  @doc false
  @spec resume_item(module() | nil, term(), String.t() | nil, keyword()) ::
          {:ok, term()} | {:error, term()}
  def resume_item(seam, item, instruction, opts),
    do: Pipelines.call(seam, :resume_item, [item, instruction, opts], {:ok, item})

  @doc false
  @spec pausable(module() | nil, String.t(), term(), keyword()) :: :ok | {:error, term()}
  def pausable(seam, run_id, target, opts),
    do: Pipelines.call(seam, :pausable, [run_id, target, opts], :ok)

  @doc false
  @spec resumed_input(module() | nil, map(), struct(), map()) :: map()
  def resumed_input(seam, input, run, decision),
    do: Pipelines.call(seam, :resumed_input, [input, run, decision], input)

  @doc false
  @spec on_run_ended(module() | nil, struct(), keyword()) :: :ok | {:error, term()}
  def on_run_ended(seam, run, opts), do: Pipelines.call(seam, :on_run_ended, [run, opts], :ok)

  @doc false
  @spec on_decision_expired(module() | nil, struct()) :: term()
  def on_decision_expired(seam, gate), do: Pipelines.call(seam, :on_decision_expired, [gate], :ok)

  @doc false
  @spec queue_held_brief(module() | nil, String.t(), String.t()) :: term()
  def queue_held_brief(seam, thread_id, tenant_id),
    do: Pipelines.call(seam, :queue_held_brief, [thread_id, tenant_id], {:ok, :none})
end
