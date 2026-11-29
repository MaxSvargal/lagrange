defmodule Mix.Tasks.Gatehouse.Openspec.Task do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Prints one task of a change: its id, text and files"
  @moduledoc """
  Prints the task a coder works on (`coding-loop/FR-1651`) instead of the
  whole `tasks.md`: its id, box and line, its text with the lines under it,
  and the files it names in backticks, then one count line.

      mix gatehouse.openspec.task CHANGE        # the first open task with no open subtask
      mix gatehouse.openspec.task CHANGE 2.1
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.Tasks

  @usage "usage: mix gatehouse.openspec.task CHANGE [TASK]"

  @impl Mix.Task
  def run(argv) do
    {change, id} =
      case argv do
        [change] -> {change, nil}
        [change, id] -> {change, id}
        _ -> Mix.raise(@usage)
      end

    file = Path.join(["openspec", "changes", change, "tasks.md"])
    path = Path.join(Gatehouse.Config.root(), file)

    tasks =
      case File.read(path) do
        {:ok, body} -> Tasks.parse(body)
        {:error, _} -> Mix.raise("gatehouse.openspec.task: no #{file}")
      end

    open = Enum.count(tasks, &(&1.box == :open and is_binary(&1.id)))

    case Tasks.current(tasks, id) do
      nil ->
        Mix.raise(
          "gatehouse.openspec.task: #{if id, do: "no task #{id}", else: "no open task"} in #{file}"
        )

      task ->
        files = Tasks.paths(task.text)

        Mix.shell().info(
          "task #{task.id} (#{task.box}, line #{task.line} of #{file}): #{task.text}\n" <>
            "files: #{if files == [], do: "none named", else: Enum.join(files, ", ")}\n" <>
            "#{open} of #{Enum.count(tasks, &is_binary(&1.id))} numbered tasks open"
        )
    end
  end
end
