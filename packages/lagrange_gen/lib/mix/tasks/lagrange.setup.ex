defmodule Mix.Tasks.Lagrange.Setup do
  use Boundary, classify_to: LagrangeGen
  @example "mix setup"
  @moduledoc """
  The product's setup after `deps.get` (`platform/FR-336`): the database
  server (`lagrange.db.preflight` with `LAGRANGE_DB_AUTOSTART=1`), the
  product's database (`ecto.create`, `ecto.migrate`), the loop
  (`lagrange.loop setup`), the OpenSpec schemas, the git hooks, the
  harnesses (`gatehouse.openspec.harnesses`) and the gate's preflight. A step
  runs when the product depends on its package; each one checks before it
  acts, so a second run changes nothing. A failed step is named with its fix
  and the next one still runs; the run then exits non-zero.

  `mix lagrange_gen.install` makes it the last task of the `setup` alias.

  ```bash
  #{@example}
  ```
  """
  @moduledoc tier: :public
  @shortdoc "Prepares a product's checkout and reports every gap"

  use Mix.Task

  @docker "install Docker (https://docs.docker.com/get-docker/)"
  @steps [
    {"services", :lagrange_kernel, ["lagrange.db.preflight"], [{"LAGRANGE_DB_AUTOSTART", "1"}],
     "start the product's database server, or set its DATABASE_URL"},
    {"database", :ecto_sql, ~w(do ecto.create --quiet + ecto.migrate --quiet), [],
     "fix the repo's configuration, then run `mix ecto.create` and `mix ecto.migrate`"},
    {"loop", :lagrange_loop, ~w(lagrange.loop setup), [],
     "set LAGRANGE_LOOP_DATABASE_URL to a Postgres server, then run `mix lagrange.loop setup`"},
    {"schemas", :gatehouse_openspec, ["gatehouse.openspec.schemas"], [],
     "run `mix gatehouse.openspec.schemas`"},
    {"hooks", :gatehouse, ["gatehouse.githooks"], [], "run `mix gatehouse.githooks`"},
    {"harnesses", :gatehouse_openspec, ["gatehouse.openspec.harnesses"], [],
     "set LAGRANGE_SETUP_HARNESSES to the harnesses to install, or none"}
  ]

  @impl Mix.Task
  def run(argv), do: run(argv, [])

  @doc false
  def run(_argv, options) do
    cmd = Keyword.get(options, :cmd, &mix/2)
    find = Keyword.get(options, :find, &System.find_executable/1)
    deps = Keyword.get_lazy(options, :deps, fn -> Map.keys(Mix.Project.deps_paths()) end)
    preflight = Keyword.get(options, :preflight, &preflight/0)
    shell = Keyword.get(options, :shell, Mix.shell())

    results =
      for {name, dep, args, env, fix} <- @steps do
        if dep in deps,
          do: step(name, cmd.(args, env), fix, find, shell),
          else: report(shell, name, :skipped, "no #{dep} dependency")
      end

    results =
      results ++
        case preflight.() do
          {:ok, line} -> [report(shell, "preflight", :ok, line)]
          {:gaps, lines} -> [report(shell, "preflight", :failed, Enum.join(lines, "\n"))]
          :skipped -> [report(shell, "preflight", :skipped, "no gatehouse dependency")]
        end

    if :failed in results, do: exit({:shutdown, 1})
    results
  end

  defp step(name, {_output, 0}, _fix, _find, shell), do: report(shell, name, :ok, nil)

  defp step(name, {output, status}, fix, find, shell) do
    fix =
      if name in ["services", "loop"] and find.("docker") == nil,
        do: "#{@docker}, or #{fix}",
        else: fix

    tail = output |> String.split("\n", trim: true) |> Enum.take(-5) |> Enum.join("\n")
    report(shell, name, :failed, "exit #{status}\n#{tail}\nfix: #{fix}")
  end

  defp report(shell, name, result, nil), do: report(shell, name, result, "")

  defp report(shell, name, result, detail) do
    line = String.trim("#{name}: #{result} #{detail}")
    if result == :failed, do: shell.error(line), else: shell.info(line)
    result
  end

  defp mix(args, env) do
    System.cmd(System.find_executable("mix") || "mix", args, env: env, stderr_to_stdout: true)
  end

  defp preflight do
    if Code.ensure_loaded?(Gatehouse.Preflight),
      do: Gatehouse.Preflight.run(root: File.cwd!()),
      else: :skipped
  end
end
