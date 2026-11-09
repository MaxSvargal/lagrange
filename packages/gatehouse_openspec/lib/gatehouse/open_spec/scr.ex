defmodule Gatehouse.OpenSpec.Scr do
  @moduledoc """
  What an SCR file says about the tasks it covers (`verification/FR-1135`).
  An SCR is accepted when it holds `Decision: accepted ...`, `Status:
  accepted` or `Status: applied`; `Status: decided` alone, or a rejected,
  withdrawn or superseded SCR, is not. Its `Covers:` lines name anchors,
  `<tasks path>#<task number>` for a task.

  `Gatehouse.OpenSpec.PersonQueue` keeps its wider rule: there an SCR
  leaves the queue once decided either way.
  """
  @moduledoc tier: :internal

  alias Gatehouse.Base

  @accepted ~r/^(Decision:\s*accepted\b|Status:\s*(accepted|applied)\b)/im
  @covers ~r/^Covers:\s*(\S+)/m

  @doc "Whether the SCR text is accepted."
  @spec accepted?(String.t()) :: boolean()
  def accepted?(text), do: Regex.match?(@accepted, text)

  @doc "The anchors the SCR text's `Covers:` lines name."
  @spec covers(String.t()) :: [String.t()]
  def covers(text), do: for([_, anchor] <- Regex.scan(@covers, text), do: anchor)

  @doc """
  The anchors that accepted SCRs under `changes` (relative to `root`)
  cover. For `:agent` each SCR is read as `base` holds it, so an acceptance
  the agent's own diff adds does not count; for anyone else, as the
  working tree holds it.
  """
  @spec sanctioned(Path.t(), String.t(), Path.t(), Gatehouse.Actor.t()) :: MapSet.t(String.t())
  def sanctioned(root, base, changes, actor) do
    for abs <- Path.wildcard(Path.join([root, changes, "*", "scr", "*.md"])),
        {:ok, text} <- [read(root, base, Path.relative_to(abs, root), actor)],
        accepted?(text),
        anchor <- covers(text),
        into: MapSet.new(),
        do: anchor
  end

  defp read(root, base, rel, :agent), do: Base.show(root, base, rel)
  defp read(root, _base, rel, _actor), do: File.read(Path.join(root, rel))
end
