defmodule Gatehouse.OpenSpec.Freeze do
  @moduledoc """
  A capability named in the `freeze:` setting does not grow
  (`testing/FR-931`): a change's delta that adds more requirements to it
  than it removes fails, naming each added requirement, unless the delta
  states a line `Freeze reason: <text>`. A stated reason passes as an
  advisory finding that prints it. Modifying a requirement stays free.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.Tree

  @section ~r/^\#\#\s+(?<verb>ADDED|MODIFIED|REMOVED|RENAMED)\s+Requirements/
  @requirement ~r/^\#\#\#\s+Requirement:\s+(?<title>.+?)\s*$/
  @reason ~r/^Freeze reason:\s*(?<reason>\S.*?)\s*$/m

  @impl true
  def findings(root) do
    case Gatehouse.OpenSpec.settings(root)[:freeze] do
      [] -> []
      frozen -> root |> Tree.load() |> tree_findings(frozen)
    end
  end

  defp tree_findings(tree, frozen) do
    for change <- tree.changes,
        {capability, path, body} <- change.deltas,
        capability in frozen,
        finding <- delta_findings(capability, path, body),
        do: finding
  end

  defp delta_findings(capability, path, body) do
    added = titles_under(body, "ADDED")
    removed = length(titles_under(body, "REMOVED"))

    cond do
      length(added) <= removed ->
        []

      reason = Regex.named_captures(@reason, body) ->
        [
          %Finding{
            rule: "capability freeze",
            file: path,
            advisory: true,
            message:
              "#{capability} is frozen; adds #{length(added)}, removes #{removed}: #{reason["reason"]}"
          }
        ]

      true ->
        for title <- added,
            do: %Finding{
              rule: "capability freeze",
              file: path,
              message:
                "#{title} adds to frozen #{capability}, removing #{removed}; " <>
                  "remove as many or state `Freeze reason: <text>` in the delta"
            }
    end
  end

  defp titles_under(body, wanted) do
    body
    |> String.split("\n")
    |> Enum.reduce({[], nil}, fn line, {acc, verb} ->
      cond do
        section = Regex.named_captures(@section, line) -> {acc, section["verb"]}
        verb != wanted -> {acc, verb}
        req = Regex.named_captures(@requirement, line) -> {[req["title"] | acc], verb}
        true -> {acc, verb}
      end
    end)
    |> elem(0)
    |> Enum.reverse()
  end
end
