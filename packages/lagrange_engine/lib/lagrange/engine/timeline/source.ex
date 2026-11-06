defmodule Lagrange.Engine.Timeline.Source do
  @moduledoc """
  A product's spans in one run's timeline (`engine/FR-599`). Each module in
  `config :lagrange_engine, Lagrange.Engine.Timeline, sources: [...]`
  returns its spans of a run, and `mix lagrange.engine.run.timeline` prints
  them beside the run's stage attempts, gates and jobs.
  """
  @moduledoc tier: :extension

  @type span :: %{
          lane: String.t(),
          name: String.t(),
          started_at: DateTime.t(),
          ended_at: DateTime.t() | nil
        }

  @doc "The spans of the run `run_id`; `ended_at` is `nil` for one still open."
  @callback spans(run_id :: String.t()) :: [span()]
end
