defmodule Gatehouse.Steal do
  @moduledoc """
  The CPU time the provider of a virtual host takes from it
  (`testing/FR-12272`): readings of the host's CPU ticks, kept for a day in a
  file, and the stolen percent between two of them.
  """
  @moduledoc tier: :public

  alias Gatehouse.HeavyRun.{Records, Room}

  @day 86_400
  @window 600

  @type reading :: {at :: integer(), total :: integer(), stolen :: integer()}

  @doc "The readings the gates of this account keep."
  @spec file() :: Path.t()
  def file, do: Path.join(Records.state_dir(), "gatehouse/steal.tsv")

  @doc """
  Adds the reading at `now` to `file` and returns those kept, oldest first;
  one of an earlier boot goes. `[]` on a host that counts no steal.
  """
  @spec note(Path.t(), DateTime.t()) :: [reading()]
  def note(file \\ file(), now \\ DateTime.utc_now()) do
    at = DateTime.to_unix(now)

    case Room.ticks() do
      nil ->
        []

      {total, stolen} ->
        kept = for {t, n, _} = r <- read(file), t > at - @day and t < at and n <= total, do: r
        readings = kept ++ [{at, total, stolen}]
        write(file, readings)
        readings
    end
  end

  @doc """
  The percent stolen over the last ten minutes: since the reading nearest to
  ten minutes before the newest one, nil with none from 1 to 20 minutes before it.
  """
  @spec recent([reading()]) :: float() | nil
  def recent([]), do: nil

  def recent(readings) do
    {now, _, _} = newest = List.last(readings)

    readings
    |> Enum.filter(fn {at, _, _} -> (now - at) in 60..(2 * @window) end)
    |> Enum.min_by(fn {at, _, _} -> abs(now - at - @window) end, fn -> nil end)
    |> then(&(&1 && percent(&1, newest)))
  end

  @doc "The percent of the CPU ticks between two readings that was stolen."
  @spec percent(reading(), reading()) :: float()
  def percent({_, t0, _}, {_, t1, _}) when t1 <= t0, do: 0.0
  def percent({_, t0, s0}, {_, t1, s1}), do: Float.round(max(s1 - s0, 0) * 100 / (t1 - t0), 1)

  defp read(file) do
    with {:ok, text} <- File.read(file) do
      for line <- String.split(text, "\n", trim: true),
          [{at, ""}, {total, ""}, {stolen, ""}] <-
            [line |> String.split("\t") |> Enum.map(&Integer.parse/1)],
          do: {at, total, stolen}
    else
      _ -> []
    end
  end

  defp write(file, readings) do
    part = "#{file}.#{System.pid()}-#{System.unique_integer([:positive])}"

    with :ok <- File.mkdir_p(Path.dirname(file)),
         :ok <- File.write(part, for({at, t, s} <- readings, do: "#{at}\t#{t}\t#{s}\n")) do
      File.rename(part, file)
    end
  end
end
