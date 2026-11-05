defmodule Mix.Tasks.Lagrange.Loop do
  use Boundary, classify_to: Lagrange.Loop
  @shortdoc "Runs an OpenSpec change through the coding loop"
  @moduledoc """
  Runs a product's OpenSpec change through the coding loop.

      mix lagrange.loop setup                     # the loop's database and the profile's OS service unit
      mix lagrange.loop run CHANGE [CHANGE ...]   # one line of changes, in order
      mix lagrange.loop run CHANGE --dry-run      # the plan and the first prompt, no agent
      mix lagrange.loop status [--json]           # this repository's runs, figures and host profile
      mix lagrange.loop log [LOOP]                # a loop's runs, steps and verdicts
      mix lagrange.loop answer RUN TEXT           # answers a parked task's ask

  `run` takes `--base REF`, `--from LOOP` (continue on that loop's
  branches), `--model NAME` (a model the settings name) and `--agent-cli
  PATH` (the agent CLI, default `claude`). It exits 0 converged, 10
  waiting on a person, 12 stalled, 16 refused for gaming, 20 harness
  fault, and 1 when it refuses to start.

  Every command first reads the host profile (`coding-loop/FR-140`), the
  file `LAGRANGE_LOOP_HOST` names or `$XDG_CONFIG_HOME/lagrange/loop_host.exs`,
  and refuses on a key a host may not set. The database is the profile's
  `database`, else `LAGRANGE_LOOP_DATABASE_URL`, else
  `ecto://localhost/lagrange_loop`.

  `setup` creates and migrates the database, then writes the OS service
  unit of the profile's `service` (`coding-loop/FR-141`): a `launchd`
  user agent, a `systemd` user unit, or nothing for `none`. The unit
  runs `mix lagrange.loop watch` in this checkout. `setup` prints the
  unit's path and the command that enables it, and never enables it.
  """
  use Mix.Task

  alias Lagrange.Loop.{HostProfile, Log, Runner, ServiceUnit, Status}

  @switches [
    base: :string,
    from: :string,
    model: :string,
    agent_cli: :string,
    dry_run: :boolean,
    json: :boolean
  ]

  @impl Mix.Task
  def run(args) do
    {opts, rest, invalid} = OptionParser.parse(args, strict: @switches)
    if invalid != [], do: Mix.raise("unknown options: #{inspect(invalid)}")
    Mix.Task.run("app.config")
    profile = HostProfile.load!(File.cwd!())

    case rest do
      ["setup"] ->
        setup(profile)

      ["run" | [_ | _] = changes] ->
        if opts[:dry_run], do: dry_run(changes, opts), else: loop(changes, opts, profile)

      ["status"] ->
        with_repo(fn -> status(profile, opts) end)

      ["log" | prefix] ->
        with_repo(fn -> log(List.first(prefix)) end)

      ["answer", run, text] ->
        with_repo(fn -> answer(run, text, opts, profile) end)

      _ ->
        Mix.raise(
          "usage: mix lagrange.loop setup | run CHANGE... | status | log [LOOP] | answer RUN TEXT"
        )
    end
  end

  defp setup(profile) do
    repo = Lagrange.Loop.Repo
    {:ok, _} = Application.ensure_all_started([:ecto_sql, :postgrex])

    case repo.__adapter__().storage_up(repo.config()) do
      :ok -> :ok
      {:error, :already_up} -> :ok
      {:error, reason} -> Mix.raise("could not create the loop's database: #{inspect(reason)}")
    end

    path = Application.app_dir(:lagrange_loop, "priv/repo/migrations")
    {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, path, :up, all: true))
    Mix.shell().info("the loop's database is ready")

    case ServiceUnit.write(profile, HostProfile.os_env()) do
      {:ok, _unit, lines} -> Enum.each(lines, fn line -> Mix.shell().info(line) end)
      {:error, reason} -> Mix.raise(reason)
    end
  end

  defp with_repo(fun) do
    {:ok, _} = Application.ensure_all_started([:ecto_sql, :postgrex, :ash])

    if !Process.whereis(Lagrange.Loop.Repo) do
      {:ok, _} = Supervisor.start_link([Lagrange.Loop.Repo], strategy: :one_for_one)
    end

    fun.()
  end

  defp status(profile, opts) do
    root = File.cwd!()

    if opts[:json],
      do: Mix.shell().info(JSON.encode!(Status.json(root, profile))),
      else: Mix.shell().info(Status.report(root, profile))
  end

  defp loop(changes, opts, profile) do
    with_repo(fn ->
      agent_opts = if cli = opts[:agent_cli], do: [executable: cli], else: []

      case Runner.run(
             File.cwd!(),
             changes,
             Keyword.take(opts, [:base, :from, :model]) ++
               [agent_opts: agent_opts, profile: profile]
           ) do
        {:refused, reasons} ->
          Mix.raise("the loop refused to start:\n" <> Enum.map_join(reasons, "\n", &"- #{&1}"))

        {:ok, outcome, loop} ->
          Mix.shell().info(
            "loop #{loop.id}: #{outcome}; see mix lagrange.loop log #{String.slice(loop.id, 0, 8)}"
          )

          if outcome == :failed, do: log(String.slice(loop.id, 0, 8))
          code = Runner.exit_code(outcome)
          if code != 0, do: exit({:shutdown, code})
      end
    end)
  end

  defp dry_run(changes, opts) do
    Mix.shell().info(
      Lagrange.Loop.Plan.text(File.cwd!(), changes, Keyword.take(opts, [:base, :model]))
    )
  end

  defp log(prefix) do
    case Log.text(File.cwd!(), prefix) do
      {:ok, text} -> Mix.shell().info(text)
      {:error, reason} -> Mix.raise(reason)
    end
  end

  defp answer(run, text, opts, profile) do
    agent_opts = if cli = opts[:agent_cli], do: [executable: cli], else: []

    case Runner.answer(File.cwd!(), run, text, agent_opts: agent_opts, profile: profile) do
      {:ok, outcome} ->
        Mix.shell().info("run #{run}: #{outcome}")
        code = Runner.exit_code(outcome)
        if code != 0, do: exit({:shutdown, code})

      {:error, reason} ->
        Mix.raise(reason)
    end
  end
end
