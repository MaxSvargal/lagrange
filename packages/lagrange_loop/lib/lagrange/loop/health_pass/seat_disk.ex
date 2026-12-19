defmodule Lagrange.Loop.HealthPass.SeatDisk do
  @moduledoc """
  The lane-gate seat directories of the health pass (`coding-loop/FR-2242`):
  the `seatdisk-ACCOUNT.txt` lines the units collector writes, `seat BYTES
  GARBAGE_BYTES PATH` or `unread PATH REASON`. A seat over `seat_max_gb`
  GiB, one whose aborted-fetch garbage is over `seat_garbage_mb` MiB, and
  one the collector could not read are each a `seatdisk:PATH` finding.
  """
  @moduledoc tier: :internal

  @gib 1_073_741_824
  @mib 1_048_576

  @doc "The findings of the collector's directory `dir`, `nil` for none."
  @spec findings(Path.t() | nil, keyword()) :: [map()]
  def findings(nil, _limits), do: []

  def findings(dir, limits) do
    for file <- Path.wildcard(Path.join(dir, "seatdisk-*.txt")),
        line <- file |> File.read!() |> String.split("\n", trim: true),
        finding <- [check(String.split(line, " ", parts: 4), file, limits)],
        finding != nil,
        do: finding
  end

  defp check(["seat", bytes, garbage, path], file, limits) do
    with {bytes, ""} <- Integer.parse(bytes),
         {garbage, ""} <- Integer.parse(garbage) do
      max = limits[:seat_max_gb]
      garbage_max = limits[:seat_garbage_mb]

      if bytes > max * @gib or garbage > garbage_max * @mib do
        finding(
          path,
          "#{path} holds #{Float.round(bytes / @gib, 1)} GiB with #{div(garbage, @mib)} MiB of " <>
            "aborted-fetch garbage; the bounds are #{max} GiB and #{garbage_max} MiB",
          file
        )
      end
    else
      _ -> finding(path, "#{path}: the collector's line does not parse", file)
    end
  end

  defp check(["unread", path | reason], file, _limits),
    do: finding(path, "#{path} could not be measured: #{Enum.join(reason, " ")}", file)

  defp check(_other, _file, _limits), do: nil

  defp finding(path, cause, file) do
    %{
      key: "seatdisk:" <> path,
      cause: cause,
      evidence: "#{file}; du -sxh #{path}; git -C #{path} count-objects -vH",
      act:
        "run `mix gatehouse.seat.prune` as the seat's account, which removes aborted-fetch files older " <>
          "than 6 h; the hourly lagrange-git-maintain pass repacks it; if it is still over, see what fills it with du"
    }
  end
end
