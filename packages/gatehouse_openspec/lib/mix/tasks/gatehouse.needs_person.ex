defmodule Mix.Tasks.Gatehouse.NeedsPerson do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Lists every decision that waits on the person, on the base and the unlanded lanes"
  @moduledoc """
  Prints the open person items of the base and of every unlanded branch
  matching `lanes: [branches:]` (`lane/*` and `loop/*`), each once with the
  branches where it is open (`verification/FR-1119`). The branches are
  read from git objects; nothing is checked out or written. `--here` reads
  the checkout's working tree only. `--within DAYS` (90) bounds the debt
  rows listed as a deadline. `--question` prints the items as one numbered
  question, critical first (`verification/FR-1120`). It exits 0 whatever
  it lists. `--accept PATH` answers an SCR as recommended: `Status:
  accepted` and a decision section by `person` on the day
  (`verification/FR-1121`).

      mix gatehouse.needs_person
      mix gatehouse.needs_person --json
      mix gatehouse.needs_person --here
      mix gatehouse.needs_person --question
      mix gatehouse.needs_person --accept openspec/changes/<id>/scr/001-x.md
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.{PersonBranches, PersonQueue, ScrStatus}

  @switches [
    json: :boolean,
    here: :boolean,
    question: :boolean,
    within: :integer,
    accept: :string
  ]

  @impl Mix.Task
  def run(args) do
    case output(Gatehouse.Config.root(), args) do
      {:error, message} -> Mix.raise(message)
      text -> Mix.shell().info(text)
    end
  end

  @doc false
  @spec output(Path.t(), [String.t()], keyword()) :: String.t() | {:error, String.t()}
  def output(root, args, opts \\ []) do
    {flags, _rest} = OptionParser.parse!(args, strict: @switches)

    if flags[:accept],
      do: accept(root, flags[:accept], Keyword.get_lazy(opts, :today, &Date.utc_today/0)),
      else: list(root, flags, Keyword.put_new(opts, :within, flags[:within] || 90))
  end

  defp list(root, flags, opts) do
    items =
      if flags[:here], do: PersonQueue.items(root, opts), else: PersonBranches.items(root, opts)

    cond do
      flags[:question] -> PersonQueue.question(items)
      flags[:json] -> PersonQueue.render(items, :json)
      true -> PersonQueue.render(items, :text)
    end
  end

  defp accept(root, path, today) do
    case File.read(Path.join(root, path)) do
      {:ok, text} ->
        File.write!(
          Path.join(root, path),
          ScrStatus.accept(text, "person", today, "as recommended")
        )

        "#{path}: accepted as recommended"

      {:error, reason} ->
        {:error, "#{path}: #{:file.format_error(reason)}"}
    end
  end
end
