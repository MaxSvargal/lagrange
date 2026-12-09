defmodule Lagrange.Loop.HealthPass.MainRepair do
  @moduledoc """
  The repair check of the health pass (`coding-loop/FR-2232`): an open
  `main_repair` item (`Lagrange.Loop.MainRepair`) whose main has been red
  for `loop: [health: [red_minutes:]]` or longer is one
  `main-repair:red:REPO` finding, and one whose sessions ended unlanded
  `Lagrange.Loop.MainRepair.tries/0` times is one `main-repair:failed:REPO`
  finding.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Steward.Repository
  alias Lagrange.Loop.Store.Item

  @doc "The findings of the open repair items at `now` under `config`."
  @spec findings(DateTime.t(), keyword()) :: [map()]
  def findings(now, config) do
    minutes = config[:health][:red_minutes]

    Item
    |> Ash.Query.filter(kind == "main_repair" and is_nil(closed_at))
    |> Ash.read!()
    |> Enum.flat_map(fn item -> red(item, now, minutes) ++ failed(item) end)
  end

  defp red(_item, _now, nil), do: []

  defp red(item, now, minutes) do
    with since when is_binary(since) <- item.data["red_since"],
         {:ok, at, _} <- DateTime.from_iso8601(since),
         age when age >= minutes * 60 <- DateTime.diff(now, at) do
      repo = Repository.name(item.repo_root)

      [
        %{
          key: "main-repair:red:" <> repo,
          cause:
            "main of #{repo} has been red since #{since} (#{div(age, 60)} minutes, bound " <>
              "#{minutes}), now at #{String.slice(item.data["sha"] || "", 0, 12)}: #{item.reason}",
          evidence: item.data["log"] || item.evidence || "",
          act:
            "read the repair sessions of #{Enum.join(item.data["changes"] || [], ", ")} " <>
              "and help the repair land; never revert main"
        }
      ]
    else
      _ -> []
    end
  end

  defp failed(item) do
    n = item.data["failures"] || 0

    if n >= Lagrange.Loop.MainRepair.tries() do
      repo = Repository.name(item.repo_root)

      [
        %{
          key: "main-repair:failed:" <> repo,
          cause:
            "#{n} repair sessions of main at #{String.slice(item.data["sha"] || "", 0, 12)} " <>
              "ended unlanded: #{Enum.join(item.data["changes"] || [], ", ")}",
          evidence: item.data["log"] || item.evidence || "",
          act: "read the sessions' asks and logs and fix main forward in a lane"
        }
      ]
    else
      []
    end
  end
end
