defmodule Mix.Tasks.Gatehouse.Instruct do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Commits the index as a person's recorded instruction"
  @moduledoc """
  Commits what is staged, or nothing, with `Approved-By: person`,
  `Approval-Rule: instruction`, `Person:`, `Instruction:` and `Covers:`
  (`verification/FR-9135`). `test_integrity` then reports the covered
  tests instead of refusing them, and `readonly` passes a path only such
  commits changed. The person is git's `user.name <user.email>` and must be
  in `persons:` of `.gatehouse.exs`; an `agent` or `runner` actor
  (`GATEHOUSE_ACTOR`) is refused. An agent runs it only on the person's
  explicit word in the conversation.

      mix gatehouse.instruct --covers test/a_test.exs,test/b_test.exs --words "move both into the kit"
  """
  use Mix.Task

  @usage "Usage: mix gatehouse.instruct --covers GLOB[,GLOB...] --words TEXT"

  @impl Mix.Task
  def run(argv) do
    {opts, _rest, _invalid} = OptionParser.parse(argv, strict: [covers: :string, words: :string])
    covers = String.split(opts[:covers] || "", ",", trim: true) |> Enum.map(&String.trim/1)

    case Gatehouse.Instruct.record(Gatehouse.Config.root(), opts[:words] || "", covers,
           actor: Gatehouse.Actor.current()
         ) do
      {:ok, sha} ->
        Mix.shell().info("recorded the instruction in #{String.slice(sha, 0, 12)}")

      {:error, text} ->
        Mix.shell().error(text <> "\n" <> @usage)
        exit({:shutdown, 1})
    end
  end
end
