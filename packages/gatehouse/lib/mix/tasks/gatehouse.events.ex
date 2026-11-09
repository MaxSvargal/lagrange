defmodule Mix.Tasks.Gatehouse.Events do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Writes the lane context file and reads the event file"
  @moduledoc """
  The event file of `Gatehouse.Events` (`verification/FR-1127`).

      mix gatehouse.events context --change C --task T --actor A --model M --effort E
      mix gatehouse.events count [--kind K] [--with-test] [--with-excluded]
      mix gatehouse.events exclude ID... --reason KEY
      mix gatehouse.events compact
      mix gatehouse.events import

  `count` skips test and excluded events unless asked (`verification/FR-1128`);
  `exclude` appends an exclusion and edits no row; `compact` folds the events
  older than `events: [retain_days:]` (180) into weekly aggregate rows;
  `import` adds the catch ledger, friction ledger and verdict rows not yet
  imported, without their text (`verification/FR-1129`).
  """
  use Mix.Task

  alias Gatehouse.Events

  @impl Mix.Task
  def run(["context" | args]) do
    path = Events.write_context(File.cwd!(), args)
    Mix.shell().info("lane context: #{path}")
  end

  def run(["count" | args]) do
    {opts, [], []} =
      OptionParser.parse(args,
        strict: [kind: :string, with_test: :boolean, with_excluded: :boolean]
      )

    Mix.shell().info(Integer.to_string(Events.count(root(), opts)))
  end

  def run(["exclude" | args]) do
    case OptionParser.parse(args, strict: [reason: :string]) do
      {[reason: reason], [_ | _] = ids, []} -> done(Events.exclude(root(), ids, reason))
      _ -> Mix.raise("usage: mix gatehouse.events exclude ID... --reason KEY")
    end
  end

  def run(["compact"]), do: done(Events.compact(root()))

  def run(["import"]) do
    case Events.Import.run(root()) do
      {:ok, count} -> Mix.shell().info("events: #{count} imported")
      error -> done(error)
    end
  end

  def run(_args),
    do: Mix.raise("usage: mix gatehouse.events context|count|exclude|compact|import")

  defp root, do: Gatehouse.Config.root()

  defp done(:ok), do: :ok
  defp done({:error, line}), do: Mix.raise(line)
end
