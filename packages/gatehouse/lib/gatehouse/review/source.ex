defmodule Gatehouse.Review.Source do
  @moduledoc """
  A source of `mix gatehouse.review` (`verification/FR-906`): a function from
  a diff to its findings, or to the reason it could not look. A source lists
  under `review: [sources: [...]]` of `.gatehouse.exs`, as a module or
  `{module, opts}`.
  """
  @moduledoc tier: :extension

  alias Gatehouse.Review.{Diff, Finding}

  @doc "The name the report gives the source."
  @callback name() :: atom()

  @doc "The findings on `diff`, or `{:not_run, reason}`."
  @callback run(Diff.t(), keyword()) :: {:ok, [Finding.t()]} | {:not_run, String.t()}
end
