defmodule Mix.Tasks.Gatehouse.Lane.Note do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Adds a decision, question, base finding or blocker to the lane's report"
  @moduledoc """
  Appends a note of KIND (`decision`, `question`, `base-finding` or
  `blocker`) with TEXT and the time to the lane's hand-back report
  (`coding-loop/FR-153`), `Gatehouse.LaneReport`, at once, so a refused
  last call loses nothing. The lane is the checkout this runs in, or the
  worktree `--lane` names.

      mix gatehouse.lane.note decision "slots from totals (design D2)"
      mix gatehouse.lane.note question "Pin the count per machine? Recommended: yes" --lane PATH
  """
  use Mix.Task

  alias Gatehouse.LaneReport

  @usage "usage: mix gatehouse.lane.note KIND TEXT [--lane PATH], KIND one of " <>
           Enum.join(LaneReport.kinds(), ", ")

  @impl Mix.Task
  def run(argv) do
    {opts, args} = OptionParser.parse!(argv, strict: [lane: :string])

    {kind, text} =
      case args do
        [kind | [_ | _] = words] -> {kind, Enum.join(words, " ")}
        _ -> Mix.raise(@usage)
      end

    lane = if opts[:lane], do: Path.expand(opts[:lane]), else: Gatehouse.Config.root()

    case LaneReport.note(lane, kind, text) do
      {:ok, _report} -> Mix.shell().info("noted #{kind} in " <> LaneReport.path(lane))
      {:error, message} -> Mix.raise("gatehouse.lane.note: " <> message)
    end
  end
end
