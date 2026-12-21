defmodule Mix.Tasks.Gatehouse.Lane.Note do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Adds a note or a landing field to the lane's report"
  @moduledoc """
  Appends a note of KIND (`decision`, `question`, `base-finding`,
  `blocker` or `live-check`) with TEXT and the time to the lane's hand-back report
  (`coding-loop/FR-153`), `Gatehouse.LaneReport`, at once, so a refused
  last call loses nothing. The lane is the checkout this runs in, or the
  worktree `--lane` names. A `live-check` note is the host check, command
  and expected value, that shows a fix delivered; the pushed hand-back block
  names it or says it is missing.

  The kinds `status`, `accept`, `queue` and `supersedes` set the report's
  `landing` section instead (`coding-loop/FR-955`), which `mix
  gatehouse.land enqueue --from-handback PATH` queues from.

      mix gatehouse.lane.note decision "slots from totals (design D2)"
      mix gatehouse.lane.note question "Pin the count per machine? Recommended: yes" --lane PATH
      mix gatehouse.lane.note live-check "mix lagrange.loop status -> prepared 0 for held changes"
      mix gatehouse.lane.note status done
      mix gatehouse.lane.note status failed gate red on registries
      mix gatehouse.lane.note accept accept/run.sh prepared
      mix gatehouse.lane.note queue --change c --rehearse "a b" --priority high
      mix gatehouse.lane.note supersedes lane/c-1
  """
  use Mix.Task

  alias Gatehouse.LaneReport

  @usage "usage: mix gatehouse.lane.note KIND TEXT [--lane PATH], KIND one of " <>
           Enum.join(LaneReport.kinds(), ", ")

  @impl Mix.Task
  def run(argv) do
    {lane, args} = lane(argv)

    {kind, text} =
      case args do
        ["queue" | [_ | _] = words] -> {"queue", Enum.map_join(words, " ", &quoted/1)}
        [kind | [_ | _] = words] -> {kind, Enum.join(words, " ")}
        _ -> Mix.raise(@usage)
      end

    lane = if lane, do: Path.expand(lane), else: Gatehouse.Config.root()

    case LaneReport.note(lane, kind, text) do
      {:ok, _report} -> Mix.shell().info("noted #{kind} in " <> LaneReport.path(lane))
      {:error, message} -> Mix.raise("gatehouse.lane.note: " <> message)
    end
  end

  # A `queue` note's text holds the enqueue options, so only `--lane` is ours.
  defp lane(argv) do
    case Enum.split_while(argv, &(&1 != "--lane")) do
      {before, ["--lane", path | rest]} -> {path, before ++ rest}
      {_before, ["--lane"]} -> Mix.raise(@usage)
      {args, []} -> {nil, args}
    end
  end

  defp quoted(word) do
    if String.contains?(word, [" ", "\t"]), do: inspect(word), else: word
  end
end
