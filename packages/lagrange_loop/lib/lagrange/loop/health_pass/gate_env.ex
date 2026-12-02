defmodule Lagrange.Loop.HealthPass.GateEnv do
  @moduledoc """
  The repeat alert of the gates' environment classes (`testing/FR-1615`):
  one finding `gate_env:CLASS:DAY` for each class the gates' stream
  recorded at least `gate_env_day` times in one UTC day, naming the rows.
  Only the day of `now` counts, so an alert resolves when its day ends.
  """
  @moduledoc tier: :internal

  @doc "The findings of the rows of the stream at `path` on the UTC day of `now`, `[]` for none."
  @spec findings(Path.t() | nil, DateTime.t(), keyword()) :: [map()]
  def findings(path, now, limits) do
    today = now |> DateTime.to_date() |> Date.to_iso8601()

    path
    |> Gatehouse.EnvClass.read()
    |> Enum.group_by(&{&1["class"], day(&1["time"])})
    |> Enum.filter(fn {{class, day}, rows} ->
      is_binary(class) and day == today and length(rows) >= limits[:gate_env_day]
    end)
    |> Enum.sort()
    |> Enum.map(fn {{class, day}, rows} -> finding(class, day, rows, path) end)
  end

  defp day(time) when is_binary(time) do
    case DateTime.from_iso8601(time) do
      {:ok, at, _offset} -> at |> DateTime.to_date() |> Date.to_iso8601()
      _ -> nil
    end
  end

  defp day(_time), do: nil

  defp finding(class, day, rows, path) do
    named =
      Enum.map_join(rows, "; ", fn row ->
        "#{row["time"]} #{row["step"]} #{row["slice"]}: #{row["line"]}"
      end)

    %{
      key: "gate_env:#{class}:#{day}",
      cause: "the gates reran #{length(rows)} units for #{class} on #{day}: #{named}",
      evidence: "#{path}, rows of class #{class} on #{day}",
      act: "find what on the gate host causes #{class} and remove it; the reruns only hide it"
    }
  end
end
