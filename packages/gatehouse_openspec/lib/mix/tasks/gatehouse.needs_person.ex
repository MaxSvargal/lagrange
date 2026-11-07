defmodule Mix.Tasks.Gatehouse.NeedsPerson do
  use Boundary, classify_to: Gatehouse.OpenSpec
  @shortdoc "Lists every decision that waits on the person, on the base and the unlanded lanes"
  @moduledoc """
  Prints the person items of the base and of the unlanded branches
  matching `lanes: [branches:]`, each once with the branches holding it,
  read from git objects (`verification/FR-1119`); it exits 0 whatever it
  lists. `--here` reads the checkout only, `--within DAYS` (90) bounds the
  deadlines, `--question` asks the items as one question
  (`verification/FR-1120`), `--accept PATH` answers an SCR as recommended
  (`verification/FR-1121`), and `--migrate [--write]` lists or makes the
  move to person files and SCR statuses (`verification/FR-1122`).

      mix gatehouse.needs_person [--json | --here | --question]
      mix gatehouse.needs_person --accept openspec/changes/<id>/scr/001-x.md
      mix gatehouse.needs_person --migrate [--write]
  """
  use Mix.Task

  alias Gatehouse.OpenSpec.{PersonBranches, PersonMigration, PersonQueue, ScrStatus}
  alias Gatehouse.OpenSpec.PersonQueue.Render

  @switches [
    json: :boolean,
    here: :boolean,
    question: :boolean,
    within: :integer,
    accept: :string,
    migrate: :boolean,
    write: :boolean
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

    cond do
      flags[:accept] ->
        accept(root, flags[:accept], Keyword.get_lazy(opts, :today, &Date.utc_today/0))

      flags[:migrate] ->
        migrate(root, flags[:write])

      true ->
        list(root, flags, Keyword.put_new(opts, :within, flags[:within] || 90))
    end
  end

  defp migrate(root, write?) do
    plans = PersonMigration.plan(root)
    listing = PersonMigration.render(plans)

    with true <- write? == true and plans != [],
         :ok <- PersonMigration.write(root, plans) do
      listing
    else
      false -> listing
      {:error, message} -> {:error, message}
    end
  end

  defp list(root, flags, opts) do
    items =
      if flags[:here], do: PersonQueue.items(root, opts), else: PersonBranches.items(root, opts)

    # A default-window run of the checkout records the items opened or closed
    # since the last (`coding-loop/FR-169`); it writes no other file.
    if flags[:here] && !flags[:within] do
      with {:error, line} <- PersonQueue.record(root, items, Keyword.take(opts, [:test])),
           do: Mix.shell().error(line)
    end

    cond do
      flags[:question] -> Render.question(items)
      flags[:json] -> Render.render(items, :json)
      true -> Render.render(items, :text)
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
