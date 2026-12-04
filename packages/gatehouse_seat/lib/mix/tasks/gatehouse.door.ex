defmodule Mix.Tasks.Gatehouse.Door do
  @shortdoc "Takes a rung's seat share before the gate compiles"
  @moduledoc """
  `mix gatehouse.door <rung> [--kind heavy|gate|light]` takes the rung's
  share of the machine's seat (`gates/FR-058`) and returns with it held by
  this Mix process, so the alias's next command compiles and runs inside
  it: `precommit: ["gatehouse.door precommit", "gatehouse.run precommit"]`.

  It runs from the installed `gatehouse_seat` archive, before any
  dependency compiles. It reads the seat's settings from
  `<git common dir>/gatehouse/config.json` (its `seat` object), never
  `.gatehouse.exs`. Without the archive, or with one at another version
  than the project's `gatehouse_seat` dependency, it prints one warning
  naming `mise install` and the run goes on unseated. A run inside a held
  share takes none.

  A heavy rung (`gates/FR-059`) takes no share here: the door enqueues
  `mix <rung>` with `mix gatehouse.heavy`, waits on its ticket and ends
  the alias with the run's exit status. A `SIGTERM` ends the wait with
  exit 143 and leaves the ticket queued, so `mix gatehouse.heavy wait ID`
  attaches to it.
  """

  use Mix.Task

  alias Gatehouse.Seat
  alias Gatehouse.Seat.Settings

  @version Mix.Project.config()[:version]
  @legacy ~w(GATEHOUSE_HEAVY_RUN GATEHOUSE_GATE_SLOT)

  @impl Mix.Task
  def run(argv) do
    {flags, args, _} = OptionParser.parse(argv, strict: [kind: :string])
    rung = List.first(args) || Mix.raise("usage: mix gatehouse.door <rung> [--kind KIND]")
    {settings, kinds} = Settings.read()
    kind = kind(flags[:kind] || kinds[rung])

    cond do
      inside?(settings) ->
        :ok

      kind == :heavy ->
        queue(rung)

      problem = archive_problem() ->
        Mix.shell().error("seat: #{problem}; this run goes unseated; run `mise install`")

      true ->
        enter(rung, kind, settings)
    end
  end

  defp queue(rung) do
    unless Mix.Task.get("gatehouse.heavy"), do: Mix.Task.run("deps.loadpaths")

    System.trap_signal(:sigterm, fn ->
      IO.puts(:stderr, "seat: mix #{rung} stopped by SIGTERM; its ticket stays queued")
      System.halt(143)
    end)

    Mix.Task.run("gatehouse.heavy", ["--", "mix", rung])
    exit({:shutdown, 0})
  end

  defp enter(rung, kind, settings) do
    request = Seat.request(rung, kind, Keyword.put(settings, :label, "mix #{rung}"))

    case Seat.take(request, settings) do
      {:ok, holder} ->
        System.at_exit(fn status -> Seat.release(holder, status) end)
        :ok

      {:refused, message} ->
        Mix.shell().error(message)
        exit({:shutdown, 1})
    end
  end

  defp inside?(settings),
    do: Seat.held?(settings) or Enum.any?(@legacy, &(System.get_env(&1, "") != ""))

  defp kind("heavy"), do: :heavy
  defp kind("light"), do: :light
  defp kind(_), do: :gate

  defp archive_problem do
    loaded = __MODULE__ |> :code.which() |> to_string()
    archives = Path.expand(Mix.path_for(:archives))
    pinned = pinned()

    cond do
      not String.starts_with?(loaded, archives <> "/") ->
        "the gatehouse_seat archive is not installed under #{archives}"

      pinned not in [nil, @version] ->
        "the gatehouse_seat archive is #{@version}, the project pins #{pinned}"

      true ->
        nil
    end
  end

  defp pinned do
    deps = Mix.Project.config()[:deps] || []

    path =
      Enum.find_value(deps, Path.join(Mix.Project.deps_path(), "gatehouse_seat"), fn
        {:gatehouse_seat, opts} when is_list(opts) -> opts[:path]
        {:gatehouse_seat, _, opts} when is_list(opts) -> opts[:path]
        _ -> nil
      end)

    with {:ok, text} <- File.read(Path.join(path, "mix.exs")),
         [_, version] <- Regex.run(~r/@version "([^"]+)"/, text) do
      version
    else
      _ -> nil
    end
  end
end
