defmodule Lagrange.Loop.Reviewer do
  @moduledoc """
  The reviewer run (`coding-loop/FR-019`, `coding-loop/FR-027`). The review
  is a turn kind like any other (`coding-loop/FR-2179`): `Lagrange.Loop.Turn.Review`
  declares it and runs it; this module keeps the entry points its callers use.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Turn

  @doc "The verdict's JSON schema."
  @spec schema() :: map()
  def schema, do: Turn.Review.schema()

  @doc "The read-only tools a reviewer session may call."
  @spec tools() :: String.t()
  def tools, do: Turn.Review.tools(%{})

  @doc "Reviews in `worktree` with `prompt`, as `Lagrange.Loop.Turn.Review.review/3`."
  @spec review(Path.t(), String.t(), map()) :: map()
  defdelegate review(worktree, prompt, ctx), to: Turn.Review
end
