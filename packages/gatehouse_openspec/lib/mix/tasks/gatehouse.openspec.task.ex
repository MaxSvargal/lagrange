defmodule Mix.Tasks.Gatehouse.Openspec.Task do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Prints one task of a change: its id, text and files"
  @moduledoc """
  Prints the task a coder works on (`coding-loop/FR-1651`) instead of the
  whole `tasks.md`: its id, box and line, its text with the lines under it,
  and the files it names in backticks, then one count line.

      mix gatehouse.openspec.task CHANGE        # the first open task with no open subtask
      mix gatehouse.openspec.task CHANGE 2.1
      mix gatehouse.openspec.task CHANGE 2.1 --record

  `--record` instead runs `task_ledger`'s record check on the task as if it
  were ticked (`verification/FR-1004`): each line `openspec: [tick_requires:]`
  names under it, reading `<path>[:<line>] -- <what>` with a path in the
  tree, or `{no-behavior: <reason>}` on its line. It exits 1 on a finding.
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.{TaskLedger, Tasks}

  @usage "usage: mix gatehouse.openspec.task CHANGE [TASK] [--record]"

  @impl Mix.Task
  def run(argv) do
    {opts, args} = OptionParser.parse!(argv, strict: [record: :boolean])

    {change, id} =
      case args do
        [change] -> {change, nil}
        [change, id] -> {change, id}
        _ -> Mix.raise(@usage)
      end

    file = Path.join(["openspec", "changes", change, "tasks.md"])
    root = Gatehouse.Config.root()

    body =
      case File.read(Path.join(root, file)) do
        {:ok, body} -> body
        {:error, _} -> Mix.raise("gatehouse.openspec.task: no #{file}")
      end

    tasks = Tasks.parse(body)

    case Tasks.current(tasks, id) do
      nil ->
        Mix.raise(
          "gatehouse.openspec.task: #{if id, do: "no task #{id}", else: "no open task"} in #{file}"
        )

      task ->
        if opts[:record], do: record(body, task, file, root), else: show(tasks, task, file)
    end
  end

  defp show(tasks, task, file) do
    open = Enum.count(tasks, &(&1.box == :open and is_binary(&1.id)))
    files = Tasks.paths(task.text)

    Mix.shell().info(
      "task #{task.id} (#{task.box}, line #{task.line} of #{file}): #{task.text}\n" <>
        "files: #{if files == [], do: "none named", else: Enum.join(files, ", ")}\n" <>
        "#{open} of #{Enum.count(tasks, &is_binary(&1.id))} numbered tasks open"
    )
  end

  defp record(body, task, file, root) do
    requires = Gatehouse.OpenSpec.settings(root)[:tick_requires] || []

    case TaskLedger.unnoted_once_ticked(body, task.id, requires, root) do
      [] ->
        Mix.shell().info("task_ledger: task #{task.id} of #{file} passes once ticked")

      found ->
        lines = Enum.map_join(requires, " and ", &"`#{&1} <path>[:<line>] -- <what>`")

        Mix.shell().error(
          Enum.map_join(found, "\n", &"#{file}: #{&1}") <>
            "\ntask_ledger: blocked once ticked; under the task line, indented, write #{lines}, " <>
            "each path a file in the tree, or put `{no-behavior: <reason>}` on the task line"
        )

        exit({:shutdown, 1})
    end
  end
end
