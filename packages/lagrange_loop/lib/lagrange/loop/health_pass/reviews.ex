defmodule Lagrange.Loop.HealthPass.Reviews do
  @moduledoc """
  The missed-review part of the health pass (`coding-loop/FR-1906`,
  `coding-loop/FR-1907`): `review:missed:daily` when the newest daily
  report under the reviews directory is older than 26 hours,
  `review:missed:weekly` when the newest weekly one is older than 8 days.
  A kind whose directory does not exist yet, before its first run, is no check.
  """
  @moduledoc tier: :internal

  @bounds [daily: 26 * 3600, weekly: 8 * 86_400]

  @doc "The findings of reviews directory `dir` at `now`, `nil` for no check."
  @spec findings(Path.t() | nil, DateTime.t()) :: [map()]
  def findings(nil, _now), do: []

  def findings(dir, now) do
    for {kind, _bound} = b <- @bounds,
        File.dir?(Path.join(dir, to_string(kind))),
        finding <- missed(dir, b, now),
        do: finding
  end

  defp missed(dir, {kind, bound}, now) do
    newest =
      Path.join([dir, to_string(kind), "*.md"])
      |> Path.wildcard()
      |> Enum.map(&File.stat!(&1, time: :posix).mtime)
      |> Enum.max(fn -> nil end)

    age = newest && DateTime.to_unix(now) - newest

    if is_nil(age) or age > bound do
      [
        %{
          key: "review:missed:#{kind}",
          cause:
            "the newest #{kind} review report is " <>
              if(age, do: "#{div(age, 3600)} hours old", else: "missing"),
          evidence: Path.join(dir, to_string(kind)),
          act:
            "read the reason in the item review:#{kind}:DATE, else the end of /var/log/lagrange-review/review.log, " <>
              "and run mix lagrange.loop review --#{kind}"
        }
      ]
    else
      []
    end
  end
end
