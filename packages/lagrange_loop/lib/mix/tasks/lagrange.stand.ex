defmodule Mix.Tasks.Lagrange.Stand do
  use Boundary, classify_to: Lagrange.Loop

  @shortdoc "Runs the loop's stand scenarios with the scripted agent"
  @moduledoc """
  The loop's simulation stand (`coding-loop/FR-2188`):

      mix lagrange.stand run [SCENARIO...] [--scratch DIR]

  Runs the named scenarios of `Lagrange.Loop.Stand.Catalog`, or all of
  them, each in a fresh scratch directory under `--scratch` (default a
  temp folder) that is removed at its end. Prints one line per scenario:
  its name, `pass` or `fail`, ticks and spent tokens. Exits non-zero when
  one fails. The scenarios' records live in a sandbox of the loop's
  database and are rolled back.
  """
  use Mix.Task

  alias Lagrange.Loop.Stand.Catalog

  @env ~w(LAGRANGE_LOOP_HOST LAGRANGE_VERDICTS GATEHOUSE_ACTOR GATEHOUSE_LOOP LAGRANGE_SESSION_ID)

  @impl Mix.Task
  def run(["run" | args]) do
    {opts, names} = OptionParser.parse!(args, strict: [scratch: :string])
    scenarios = scenarios(names)

    scratch =
      opts[:scratch] ||
        Path.join(System.tmp_dir!(), "lagrange-stand-#{System.unique_integer([:positive])}")

    results = with_repo(fn -> Enum.map(scenarios, &run_one(&1, scratch)) end)
    if opts[:scratch] == nil, do: File.rm_rf!(scratch)

    case Enum.count(results, &(&1.result == :fail)) do
      0 -> :ok
      n -> Mix.raise("#{n} of #{length(results)} stand scenario(s) failed")
    end
  end

  def run(_args), do: Mix.raise("usage: mix lagrange.stand run [SCENARIO...] [--scratch DIR]")

  defp scenarios([]), do: Catalog.all()

  defp scenarios(names) do
    for name <- names do
      Catalog.fetch(name) ||
        Mix.raise(
          "no stand scenario #{name}; known: #{Enum.map_join(Catalog.all(), ", ", & &1.name)}"
        )
    end
  end

  defp run_one(scenario, scratch) do
    dir = Path.join(scratch, scenario.name)
    File.rm_rf!(dir)
    File.mkdir_p!(dir)

    result =
      try do
        with_env(dir, fn -> Catalog.run(scenario, dir) end)
      after
        File.rm_rf!(dir)
      end

    Mix.shell().info(line(result))
    if result.failure, do: Mix.shell().info("  " <> result.failure)
    result
  end

  defp line(result) do
    open = if result.open, do: " (open: #{result.open})", else: ""
    "#{result.name} #{result.result} ticks #{result.ticks || "-"} spent #{result.spent}#{open}"
  end

  defp with_env(dir, fun) do
    before = Map.new(@env, &{&1, System.get_env(&1)})

    put(%{
      "LAGRANGE_LOOP_HOST" => Path.join(dir, "no_loop_host.exs"),
      "LAGRANGE_VERDICTS" => Path.join([dir, "verdicts", "stream.jsonl"]),
      "GATEHOUSE_ACTOR" => "person",
      "GATEHOUSE_LOOP" => nil,
      "LAGRANGE_SESSION_ID" => nil
    })

    try do
      fun.()
    after
      put(before)
    end
  end

  defp put(env) do
    for {name, value} <- env,
        do: if(value, do: System.put_env(name, value), else: System.delete_env(name))
  end

  # A repo already running (a test's sandbox) is used as it is; otherwise
  # the loop's database is opened in a sandbox that rolls every record back.
  defp with_repo(fun) do
    repo = Lagrange.Loop.Repo

    if Process.whereis(repo) do
      fun.()
    else
      Mix.Task.run("app.config")
      {:ok, _} = Application.ensure_all_started([:ecto_sql, :postgrex, :ash])

      {:ok, sup} =
        Supervisor.start_link([{repo, pool: Ecto.Adapters.SQL.Sandbox, pool_size: 10}],
          strategy: :one_for_one
        )

      :ok = Ecto.Adapters.SQL.Sandbox.checkout(repo, ownership_timeout: :infinity)
      Ecto.Adapters.SQL.Sandbox.mode(repo, {:shared, self()})

      try do
        fun.()
      after
        Ecto.Adapters.SQL.Sandbox.checkin(repo)
        Supervisor.stop(sup)
      end
    end
  end
end
