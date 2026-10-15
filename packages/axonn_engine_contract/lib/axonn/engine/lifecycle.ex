defmodule Axonn.Engine.Lifecycle do
  @moduledoc """
  What a product does when the engine pauses, resumes, ends or expires a run
  (`agents/FR-392`), declared as its pipeline's `lifecycle module`. Every
  callback is optional, and an absent one does nothing.

  A callback handed a run, a gate or a scope receives the engine's struct of
  that name, typed `struct()` here.
  """

  @doc "Parks the product's own work for a run the person stopped."
  @callback on_pause(run_id :: String.t(), opts :: keyword()) ::
              {:ok, term()} | {:error, term()}

  @doc "Lets that work go on, carrying the person's sentence."
  @callback on_resume(run_id :: String.t(), sentence :: String.t() | nil, opts :: keyword()) ::
              {:ok, term()} | {:error, term()}

  @doc "`:ok` when a sentence about `target` can reach the parked work, or why not."
  @callback pausable(run_id :: String.t(), target :: term(), opts :: keyword()) ::
              :ok | {:error, term()}

  @doc "Ends the product's work for a run being torn down."
  @callback on_run_ended(run :: struct(), opts :: keyword()) :: :ok | {:error, term()}

  @doc "Told after the commit that a run's gate expired."
  @callback on_decision_expired(gate :: struct()) :: term()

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

  @optional_callbacks on_pause: 2,
                      on_resume: 3,
                      pausable: 3,
                      on_run_ended: 2,
                      on_decision_expired: 1,
                      start_held_brief: 2,
                      send_held_brief_now: 5
end
