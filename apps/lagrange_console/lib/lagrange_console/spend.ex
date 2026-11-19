defmodule LagrangeConsole.Spend do
  @moduledoc """
  Tokens and dollars (`monitoring-console/FR-005`): per account, change and
  day from turn events, each account's use against the limit it reports
  as `account.limit`, near it from 90 %, and the dollars and agent hours
  per archived change: its dollars from its state, else from its turns.
  """
  alias LagrangeConsole.Schedule

  @near 0.9

  @doc "The totals of the turn events `turns` per account, per change and per day."
  @spec totals([map()]) :: %{
          accounts: [map()],
          changes: [map()],
          days: [map()],
          tokens: number(),
          usd: number()
        }
  def totals(turns) do
    %{
      accounts: sum_by(turns, &(&1.account || "unknown")),
      changes: sum_by(turns, &(&1.change || "none")),
      days: turns |> sum_by(&Date.to_iso8601(DateTime.to_date(&1.at))) |> Enum.sort_by(& &1.key),
      tokens: Enum.sum(Enum.map(turns, &Schedule.tokens/1)),
      usd: Enum.sum(Enum.map(turns, &usd/1))
    }
  end

  @doc "Each `account.limit` state as its account, used share and window, marked near from 90 %."
  @spec limits([struct()]) :: [map()]
  def limits(states) do
    for %{subject_kind: "account.limit", subject_key: account, value: value} <- states,
        is_number(value["used"]) do
      %{
        account: account,
        used: value["used"],
        window: value["window"],
        near?: value["used"] >= @near
      }
    end
    |> Enum.sort_by(& &1.used, :desc)
  end

  @doc "The dollars and agent hours of each archived change of `changes`, from its state and `turns`."
  @spec per_change([struct()], [map()]) :: [map()]
  def per_change(changes, turns) do
    by_change = Enum.group_by(turns, &{&1.repo, &1.change})

    for %{subject_key: key, value: %{"status" => "archived"} = value} <- changes,
        [repo, name] <- [String.split(key, "/", parts: 2)],
        events <- [Map.get(by_change, {repo, name}, [])],
        stated <- [number(value["spent_usd"])],
        events != [] or stated > 0 do
      %{
        repo: repo,
        change: name,
        usd: max(stated, Enum.sum(Enum.map(events, &usd/1))),
        hours: Enum.sum(Enum.map(events, &number(&1.data["wall_ms"]))) / 3_600_000
      }
    end
    |> Enum.sort_by(& &1.usd, :desc)
  end

  defp sum_by(turns, key) do
    turns
    |> Enum.group_by(key)
    |> Enum.map(fn {k, events} ->
      %{
        key: k,
        tokens: Enum.sum(Enum.map(events, &Schedule.tokens/1)),
        usd: Enum.sum(Enum.map(events, &usd/1))
      }
    end)
    |> Enum.sort_by(& &1.usd, :desc)
  end

  defp usd(event), do: number(event.data["usd"])

  defp number(value) when is_number(value), do: value
  defp number(_value), do: 0
end
