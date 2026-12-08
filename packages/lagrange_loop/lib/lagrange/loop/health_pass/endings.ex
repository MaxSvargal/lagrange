defmodule Lagrange.Loop.HealthPass.Endings do
  @moduledoc """
  The endings part of the health pass (`coding-loop/FR-2240`): each step
  warning and debt row group of checkout `root` that ends within its notice
  days (`Gatehouse.Endings`, `verification/FR-9136`) is the finding
  `ending:KEY`, naming the item, its date and its owner, and `tasks/2` opens
  one direction to the orchestrator to pay it, once per ending.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Direction

  @prefix "ending:"

  @doc "The findings of checkout `root` on the day of `now`; `opts` go to `Gatehouse.Endings.near/3`."
  @spec findings(Path.t() | nil, DateTime.t(), keyword()) :: [map()]
  def findings(root, now, opts \\ [])
  def findings(nil, _now, _opts), do: []

  def findings(root, now, opts) do
    for e <- Gatehouse.Endings.near(root, DateTime.to_date(now), opts) do
      %{
        key: @prefix <> e.key,
        cause: Gatehouse.Endings.text(e),
        evidence: e.file || "mix gatehouse.brief --gates (in #{root})",
        act: "pay it before #{e.until} in a lane; the direction the pass opened tracks it"
      }
    end
  rescue
    error ->
      [
        %{
          key: @prefix <> "pass",
          cause: "the endings check raised: #{Exception.message(error)}",
          evidence: ".gatehouse.exs (in #{root})",
          act: "fix the setting or the gates module the error names"
        }
      ]
  end

  @doc """
  Opens a direction to pay each ending finding of `findings` that no
  direction of `root` names yet; the keys it opened.
  """
  @spec tasks(Path.t(), [map()]) :: [String.t()]
  def tasks(root, findings) do
    named = MapSet.new(Direction.list(root), & &1.data["source"])

    for %{key: @prefix <> rest = key} = f <- findings,
        rest != "pass",
        not MapSet.member?(named, key),
        {:ok, _} <- [Direction.open(root, direction(key, f))],
        do: key
  end

  defp direction(key, f),
    do: %{
      decision: "pay the debt that ends soon: #{f.cause}",
      reason: "an end date passed with open findings turns every gate red at once",
      done:
        "the item is paid or its date moved in a landed commit, and the alert #{key} resolved",
      evidence: f.evidence,
      metric: "endings passed with open findings",
      source: key,
      tool: "health-pass"
    }
end
