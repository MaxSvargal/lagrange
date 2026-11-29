defmodule Mix.Tasks.Gatehouse.Remote do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Runs a gate on a remote seat, attached or detached, and asks a detached run"
  @moduledoc """
  A gate run on a remote seat that outlives this end's connection
  (`testing/FR-1446`, `deployment/FR-482`, `deployment/FR-483`).

      mix gatehouse.remote GATE [REF] [--seat NAME] [--detach]
      mix gatehouse.remote attach ID [--seat NAME]
      mix gatehouse.remote status ID [--seat NAME]

  GATE is `precommit`, `prepush` or `step:NAME`; REF defaults to the clean
  HEAD, else the working tree. The seat is one of
  `Gatehouse.HeavyRun.Remote.seats/1`, the first when none is named. An
  attach or status that reads an ended run records its verdict on its tree.
  """

  use Mix.Task

  alias Gatehouse.HeavyRun.Remote

  @lost 255

  @impl Mix.Task
  def run(args) do
    {opts, rest} = OptionParser.parse!(args, strict: [seat: :string, detach: :boolean])
    root = Gatehouse.Config.root()
    seat = seat(root, opts[:seat])

    case rest do
      [verb, id] when verb in ["attach", "status"] -> ask(seat, root, verb, id)
      [gate | ref] when length(ref) <= 1 -> start(seat, root, gate, List.first(ref), opts)
      _ -> usage()
    end
  end

  defp start(seat, root, gate, ref, opts) do
    case Remote.start(seat, root, gate, ref: ref, detach: opts[:detach]) do
      {:detached, id} ->
        IO.puts(
          "gatehouse.remote: run #{id} on #{seat.name} goes on; attach with: #{attach(id, seat)}"
        )

      {:ran, status} ->
        done(status)

      {:refused, reason} ->
        Mix.shell().error("gatehouse.remote: #{seat.name} #{reason}")
        exit({:shutdown, 1})
    end
  end

  defp ask(seat, root, verb, id) do
    case Remote.follow(seat, [verb, id], nil) do
      {@lost, _lines} when verb == "attach" ->
        IO.puts(
          "gatehouse.remote: lost the connection to #{seat.name}; run #{id} goes on, " <>
            "attach again with: #{attach(id, seat)}"
        )

        exit({:shutdown, @lost})

      {status, lines} ->
        Remote.settle(seat, root, lines)
        done(status)
    end
  end

  defp attach(id, seat), do: "mix gatehouse.remote attach #{id} --seat #{seat.name}"

  defp done(0), do: :ok
  defp done(status), do: exit({:shutdown, status})

  defp seat(root, name) do
    seats = Remote.seats(root)

    case Enum.find(seats, &(name == nil or &1.name == name)) do
      nil ->
        Mix.shell().error("gatehouse.remote: no remote seat #{name || "is configured"}")
        exit({:shutdown, 2})

      seat ->
        seat
    end
  end

  defp usage do
    Mix.shell().error(
      "usage: mix gatehouse.remote GATE [REF] [--seat NAME] [--detach] | attach ID | status ID"
    )

    exit({:shutdown, 2})
  end
end
