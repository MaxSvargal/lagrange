defmodule Mix.Tasks.Gatehouse.Seat.Install do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Registers this repository on the seat and installs the daily prune agent"
  @moduledoc """
  Adds this repository's main checkout to `~/.config/lagrange/seat-repos` and,
  on macOS, installs and loads the LaunchAgent `dev.lagrange.seat.prune` that
  runs `mix gatehouse.seat.prune` every day (`testing/FR-1342`). Run again, it
  changes nothing and says so. `--no-load` writes the plist and does not call
  `launchctl`. Where the seat is not macOS it registers the repository and
  writes no plist.

      mix gatehouse.seat.install [--no-load]
  """
  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _rest} = OptionParser.parse!(argv, strict: [load: :boolean])

    case Gatehouse.Seat.Prune.install(Gatehouse.Config.root(), opts) do
      {:ok, lines} -> Enum.each(lines, fn line -> Mix.shell().info(line) end)
      {:error, message} -> Mix.raise("gatehouse.seat.install: " <> message)
    end
  end
end
