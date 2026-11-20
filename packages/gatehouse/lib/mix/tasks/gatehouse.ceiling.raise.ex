defmodule Mix.Tasks.Gatehouse.Ceiling.Raise do
  use Boundary, classify_to: Gatehouse
  @shortdoc "A person raises a ceiling in one commit the gates recognize"
  @moduledoc """
  Writes `VALUE` to the ceiling file of `NAME` and commits only that file
  with `Approved-By: person`, `Person:` and `Ceiling-Raise: NAME OLD NEW`
  (`verification/FR-1277`), so the ceiling and readonly checks allow the
  raise on any branch. The person is git's `user.name <user.email>` and must
  be in `persons:` of `.gatehouse.exs`; an `:agent` or `:runner` actor
  (`GATEHOUSE_ACTOR`) is refused and nothing is written.

      mix gatehouse.ceiling.raise quarantine 12 --reason "two suites joined"
  """
  use Mix.Task

  @usage "Usage: mix gatehouse.ceiling.raise NAME VALUE --reason TEXT"

  @impl Mix.Task
  def run(argv) do
    {name, value, reason} = parse!(argv)
    root = Gatehouse.Config.root()

    case Gatehouse.Ceilings.raise_ceiling(root, name, value,
           actor: Gatehouse.Actor.current(),
           reason: reason
         ) do
      {:ok, sha} ->
        Mix.shell().info("#{name}: raised to #{value} in #{sha}")

      {:error, text} ->
        Mix.shell().error(text)
        exit({:shutdown, 1})
    end
  end

  defp parse!(argv) do
    with {opts, [name, value], []} <- OptionParser.parse(argv, strict: [reason: :string]),
         reason when is_binary(reason) and reason != "" <- opts[:reason],
         {value, ""} <- Integer.parse(value) do
      {name, value, reason}
    else
      _ -> Mix.raise(@usage)
    end
  end
end
