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
  it lists.

      mix gatehouse.needs_person
      mix gatehouse.needs_person --json
      mix gatehouse.needs_person --here
      mix gatehouse.needs_person --question
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.{PersonBranches, PersonQueue}

  @impl Mix.Task
  def run(args), do: Gatehouse.Config.root() |> output(args) |> Mix.shell().info()

  @doc false
  @spec output(Path.t(), [String.t()], keyword()) :: String.t()
  def output(root, args, opts \\ []) do
    {flags, _rest} =
      OptionParser.parse!(args,
        strict: [json: :boolean, here: :boolean, question: :boolean, within: :integer]
      )

    opts = Keyword.put_new(opts, :within, flags[:within] || 90)

    items =
      if flags[:here], do: PersonQueue.items(root, opts), else: PersonBranches.items(root, opts)

    cond do
      flags[:question] -> PersonQueue.question(items)
      flags[:json] -> PersonQueue.render(items, :json)
      true -> PersonQueue.render(items, :text)
    end
  end
end
