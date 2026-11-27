defmodule Gatehouse.Seat.Lines do
  @moduledoc "The lines a waiting or admitted run prints, and the sizes and ages in status lines."

  alias Gatehouse.Seat

  @doc "The line of a run that waits."
  @spec wait(Seat.request(), map(), keyword()) :: String.t()
  def wait(request, why, opts) do
    on = Enum.map_join(why.holders, ", ", &"#{&1["run"]} #{&1["label"] || &1["rung"]}")

    because =
      case why do
        %{behind: first} -> "behind #{first["run"]}"
        %{short: short} -> "short: " <> Enum.map_join(short, ", ", &to_string/1)
      end

    "seat: #{request.label} (run #{request.run}) waits at #{Seat.dir(opts)}, place #{why.place}, " <>
      "for #{size(request)}; #{because}" <> if(on == "", do: "", else: "; held by #{on}")
  end

  @doc "The line of a run that holds its share."
  @spec held(Seat.holder(), keyword()) :: String.t()
  def held(holder, opts) do
    "seat: #{holder.request.label} (run #{holder.request.run}) holds #{size(holder.request)} " <>
      "at #{Seat.dir(opts)}"
  end

  @doc "A share's size."
  @spec size(map()) :: String.t()
  def size(%{cpu: cpu, memory_mb: memory}), do: "#{cpu} CPUs #{gib(memory)} GiB"
  def size(%{"cpu" => cpu, "memory_mb" => memory}), do: "#{cpu} CPUs #{gib(memory)} GiB"

  @doc "MiB as GiB."
  @spec gib(integer()) :: number()
  def gib(mb) when rem(mb, 1024) == 0, do: div(mb, 1024)
  def gib(mb), do: Float.round(mb / 1024, 1)

  @doc "The time since `since`, in minutes and seconds."
  @spec age(integer(), integer() | nil) :: String.t()
  def age(_now, nil), do: "?"

  def age(now, since) do
    seconds = max(now - since, 0)
    "#{div(seconds, 60)}m #{String.pad_leading(Integer.to_string(rem(seconds, 60)), 2, "0")}s"
  end
end
