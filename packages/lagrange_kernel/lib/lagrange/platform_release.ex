defmodule Lagrange.Platform.Release do
  use Lagrange.Boundary,
    top_level?: true,
    deps: [
      Lagrange.Accounts,
      Lagrange.Operators,
      Lagrange.Platform.Application,
      Lagrange.Platform.Config,
      Lagrange.Platform.Migrations,
      Lagrange.Platform.RowLevelSecurity,
      Lagrange.Platform.Starter,
      Lagrange.Product
    ],
    dirty_xrefs: [
      Lagrange.Accounts.PlatformRoles,
      Lagrange.Product.Upgrade,
      Lagrange.Product.Upgrade.Connection,
      Lagrange.Product.Upgrade.Layout,
      Lagrange.Product.Upgrade.RootPin
    ]

  @moduledoc """
  The release helpers every product's release module composes
  (`platform/FR-050`), reachable from an extracted release with no Mix.

      roles ---> migrate ---> own ---> verify
        |           |          |         |
        su         app         su       app

  Every helper acts on `repo/0`. `roles` and `own` need a superuser, so they
  run only when one is given in `LAGRANGE_DB_SUPERUSER`/`LAGRANGE_DB_SUPERPASS` and
  report `skipped` otherwise; `verify` runs on both paths. The SQL lives in
  `Lagrange.Platform.Release.Database`.

  No function here takes a password: a credential passed in would leak through
  env files, deploy logs and `ps`.
  """
  @moduledoc tier: :public

  require Logger

  alias Lagrange.Platform.Release.Database

  @type step :: {String.t(), (-> step_result())}
  @type step_result ::
          {:ok, String.t() | [String.t()]} | {:skipped, String.t()} | {:error, term()}

  @doc "The product's repo, the one `config :lagrange_kernel, :repo` names (`platform/FR-004`)."
  @spec repo() :: module()
  defdelegate repo, to: Lagrange.Platform.Config

  @doc """
  The files that name a product suite's template database, which a test helper
  passes as `LagrangeTestKit.start/1`'s `:template` (`testing/FR-078`).
  """
  @spec template_files() :: [Path.t()]
  def template_files do
    package = Path.expand("../..", __DIR__)

    Enum.map(
      ~w(lib/lagrange/platform_release_database.ex lib/lagrange/platform_release_template.ex
         lib/mix/tasks/lagrange.db.roles.ex lib/mix/tasks/lagrange.db.own.ex lib/mix/tasks/lagrange.migrate.ex),
      &Path.join(package, &1)
    ) ++ Path.wildcard(Path.join(package, "test/support/migrations/*.exs"))
  end

  @doc """
  The commit this release was built from, read from `COMMIT` at the release
  root (`deployment/FR-020/S1`); `"unknown"` outside a release.
  """
  @spec commit(Path.t()) :: String.t()
  def commit(root \\ to_string(:code.root_dir())) do
    case File.read(Path.join(root, "COMMIT")) do
      {:ok, body} -> String.trim(body)
      {:error, _} -> "unknown"
    end
  end

  @doc """
  Creates the application role and the product database, and revokes
  `PUBLIC`'s `CONNECT` on it, when a superuser was provided. Without
  `LAGRANGE_DB_SUPERUSER` this returns `{:skipped, _}`; `verify/0` checks the
  host's provisioning.
  """
  @spec roles() :: {:ok, [String.t()]} | {:skipped, String.t()} | {:error, term()}
  def roles do
    config = start_postgrex()

    case Database.superuser_config(config) do
      nil -> {:skipped, "LAGRANGE_DB_SUPERUSER unset; the host provisioned roles and database"}
      superuser -> Database.roles(superuser, config)
    end
  end

  @doc """
  Makes the application role own every public table and sequence, when a
  superuser was provided (see `roles/0`). Otherwise the application role ran
  the migrations and already owns the tables; `verify/0` checks.
  """
  @spec own() :: {:ok, String.t()} | {:skipped, String.t()} | {:error, term()}
  def own do
    config = start_postgrex()

    case Database.superuser_config(config) do
      nil ->
        {:skipped, "LAGRANGE_DB_SUPERUSER unset; the application role ran the migrations"}

      superuser ->
        Database.own(Keyword.put(superuser, :database, config[:database]), config[:username])
    end
  end

  @doc """
  Reads back, as the release's own credential, what the chain was for. See
  `Lagrange.Platform.Release.Database.verify/1`.
  """
  @spec verify() :: {:ok, String.t()} | {:error, String.t()}
  def verify, do: Database.verify(start_postgrex())

  @doc """
  Applies every pending migration of each layer the repo's `migration_apps`
  names (`platform/FR-047`), with the repo started only for the run, running
  the moves each pending contraction names before it
  (`Lagrange.Platform.Migrations.migrate_moving/3`), then switches row-level
  security on the tenant tables as configured (`platform/FR-078`).
  """
  @spec migrate() :: {:ok, [integer()]} | {:error, term()}
  def migrate do
    load()

    {:ok, result, _apps} =
      Ecto.Migrator.with_repo(repo(), fn repo ->
        with {:ok, _} = done <-
               run_bounded(
                 repo,
                 &Lagrange.Platform.Migrations.migrate_moving(repo, nil, dynamic_repo: &1)
               ) do
          Lagrange.Platform.RowLevelSecurity.apply(repo)
          done
        end
      end)

    result
  end

  @lock_attempts 6

  @doc false
  @spec run_bounded(module(), (pid() -> result)) :: result when result: term()
  def run_bounded(repo, fun) do
    parameters =
      Keyword.merge(repo.config()[:parameters] || [],
        statement_timeout: "15min",
        lock_timeout: "5s"
      )

    {:ok, pid} =
      repo.start_link(
        name: nil,
        pool: DBConnection.ConnectionPool,
        pool_size: 2,
        parameters: parameters
      )

    try do
      retry_lock_waits(fn -> fun.(pid) end, 1)
    after
      Supervisor.stop(pid)
    end
  end

  defp retry_lock_waits(fun, attempt) do
    fun.()
  rescue
    error in Postgrex.Error ->
      if error.postgres[:code] == :lock_not_available and attempt < @lock_attempts do
        Logger.warning("migration lock wait gave up (attempt #{attempt}); retrying")
        Process.sleep(attempt * 1_000)
        retry_lock_waits(fun, attempt + 1)
      else
        reraise error, __STACKTRACE__
      end
  end

  @doc """
  Rolls `repo` back to `version`, the inverse of `migrate/0`. Not a setup
  step; it is for an operator on a host with no Mix.
  """
  @spec rollback(module(), integer()) :: {:ok, [integer()]}
  def rollback(repo, version) do
    load()

    {:ok, reverted, _apps} =
      Ecto.Migrator.with_repo(repo, fn repo ->
        run_bounded(
          repo,
          &Ecto.Migrator.run(repo, Lagrange.Platform.Migrations.paths(repo), :down,
            to: version,
            dynamic_repo: &1
          )
        )
      end)

    {:ok, reverted}
  end

  @doc "The platform's setup steps, in order, for `run_steps/1`."
  @spec steps() :: [step()]
  def steps do
    [
      {"roles", &roles/0},
      {"migrate", fn -> migrated(migrate()) end},
      {"own", &own/0},
      {"verify", &verify/0}
    ]
  end

  @doc false
  @spec migrated({:ok, [integer()]} | {:error, term()}) :: step_result()
  def migrated({:ok, applied}), do: {:ok, "#{length(applied)} migration(s) applied"}
  def migrated(error), do: error

  @doc """
  Runs `steps` in order and prints each result as `setup: NAME ok|skipped`.
  At the first `{:error, _}` or raise it prints `setup: NAME FAILED` and the
  reason, and halts with status 1: an operator needs the step's name, not a
  stacktrace that reads as broken tooling.
  """
  @spec run_steps([step()]) :: :ok
  def run_steps(steps) do
    Enum.each(steps, fn {name, fun} -> step(name, fun) end)
  end

  @doc """
  The whole deploy chain (`platform/FR-224`), halting non-zero on the first
  failure: `setup_steps/1` for the configured product through `run_steps/1`.
  Re-running it is a no-op.
  """
  @spec setup() :: :ok | no_return()
  def setup do
    load()

    case setup_steps(Lagrange.Config.get_env(:lagrange_kernel, :product)) do
      {:ok, steps} ->
        run_steps(steps)
        IO.puts("setup: complete")

      {:error, message} ->
        IO.puts(:stderr, "setup: #{message}")
        System.halt(1)
    end
  end

  @doc """
  The steps `setup/0` runs: `kernel` (`steps/0`, `harden` before `verify`,
  and `rename_workers`), then each registered extension's `setup_steps/0` in
  registration order, the product's own extension last. `{:error, message}`
  names a step two of them declare.
  """
  @spec setup_steps(module() | nil, [step()]) :: {:ok, [step()]} | {:error, String.t()}
  def setup_steps(product, kernel \\ kernel_steps()) do
    declared =
      for extension <- own_last(product),
          step <- Lagrange.Extension.get(extension, :setup_steps) do
        {extension, step}
      end

    owners = Enum.map(kernel, fn {name, _fun} -> {name, Lagrange.Platform.Kernel} end)

    declared
    |> Enum.map(fn {extension, {name, _fun}} -> {name, extension} end)
    |> then(&(owners ++ &1))
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.filter(fn {_name, by} -> length(by) > 1 end)
    |> case do
      [] ->
        {:ok, kernel ++ Enum.map(declared, &elem(&1, 1))}

      duplicates ->
        {:error,
         Enum.map_join(duplicates, "; ", fn {name, by} ->
           "step #{inspect(name)} is declared by #{Enum.map_join(by, " and ", &inspect/1)}"
         end)}
    end
  end

  defp kernel_steps do
    {verify, steps} = List.keytake(steps(), "verify", 0)
    steps ++ [{"harden", &harden/0}, verify, {"rename_workers", &rename_workers/0}]
  end

  defp own_last(product) do
    app = product && Application.get_application(product)

    product
    |> Lagrange.Platform.Application.contributors()
    |> Enum.reject(&(&1 == Lagrange.Platform.Kernel))
    |> Enum.sort_by(&(app != nil and Application.get_application(&1) == app))
  end

  @doc """
  Revokes `CONNECT` on the platform database from `PUBLIC` on `repo/0`'s
  own server, then reads it back.
  """
  @spec harden() :: {:ok, String.t()} | {:error, term()}
  def harden, do: Database.revoke_public(start_postgrex())

  @doc """
  Points the jobs waiting in `oban_jobs` under a worker name an extension's
  `renamed_workers/0` lists at its current module (`platform/FR-230`).
  Idempotent; `{:ok, line}` names how many moved.
  """
  @spec rename_workers() :: {:ok, String.t()} | {:error, term()}
  def rename_workers do
    case renamed_workers() do
      renames when renames == %{} ->
        {:ok, "no renamed workers"}

      renames ->
        with_repo([:ecto_sql], fn -> rename_workers(repo(), renames) end)
    end
  end

  @doc false
  @spec rename_workers(module(), %{String.t() => module()}) ::
          {:ok, String.t()} | {:error, term()}
  def rename_workers(repo, renames) do
    {former, current} =
      renames |> Enum.map(fn {from, to} -> {from, inspect(to)} end) |> Enum.unzip()

    sql = """
    UPDATE oban_jobs AS j SET worker = r.current
    FROM unnest($1::text[], $2::text[]) AS r(former, current)
    WHERE j.worker = ANY($1) AND j.worker = r.former
      AND j.state IN ('available', 'scheduled', 'retryable')
    """

    with {:ok, %{num_rows: count}} <- repo.query(sql, [former, current]) do
      {:ok, "#{count} job(s) moved to their current worker"}
    end
  end

  @doc "The former worker names every running extension maps to its current module."
  @spec renamed_workers() :: %{String.t() => module()}
  def renamed_workers do
    product = Lagrange.Config.get_env(:lagrange_kernel, :product)

    product
    |> Lagrange.Platform.Application.contributors()
    |> Enum.reduce(%{}, &Map.merge(&2, Lagrange.Extension.get(&1, :renamed_workers)))
  end

  @doc """
  Rewrites the database `DATABASE_URL` names into the sanitized export the
  rehearsal loads and leaves `latest.dump.age` in `dir`, encrypted to
  `LAGRANGE_REHEARSAL_RECIPIENT` (`platform/FR-229`). Point it at a scratch
  restore, never the serving cluster. See `Lagrange.Platform.Release.RehearsalExport`.

      bin/<release> eval 'Lagrange.Platform.Release.rehearsal_export("/var/lib/<release>/rehearsal")'
  """
  @spec rehearsal_export(Path.t(), keyword()) :: :ok | no_return()
  def rehearsal_export(dir, opts \\ []) do
    operator_command(fn -> Lagrange.Platform.Release.RehearsalExport.run(dir, opts) end)
  end

  @doc """
  Runs the operator command `name` an extension's `operator_commands/0`
  declares with `args`, through `operator_command/1` (`platform/FR-225`).
  An unknown name prints the commands and halts with status 1.
  """
  @spec op(String.t(), [String.t()]) :: :ok | no_return()
  def op(name, args) do
    load()

    case operator(name) do
      {:ok, {module, function}} -> operator_command(fn -> apply(module, function, args) end)
      :error -> print({:error, unknown_operator(name)})
    end
  end

  @doc "Every declared operator command as `{name, {module, function}, summary}`, sorted by name."
  @spec operator_commands() :: [{String.t(), {module(), atom()}, String.t()}]
  def operator_commands do
    :lagrange_kernel
    |> Lagrange.Config.get_env(:product)
    |> Lagrange.Platform.Application.contributors()
    |> Enum.flat_map(&Lagrange.Extension.get(&1, :operator_commands))
    |> Enum.sort_by(&elem(&1, 0))
  end

  @doc false
  @spec operator(String.t()) :: {:ok, {module(), atom()}} | :error
  def operator(name) do
    case List.keyfind(operator_commands(), name, 0) do
      {^name, mfa, _summary} -> {:ok, mfa}
      nil -> :error
    end
  end

  @doc false
  @spec unknown_operator(String.t()) :: String.t()
  def unknown_operator(name) do
    lines =
      Enum.map_join(operator_commands(), "\n", fn {n, _, summary} -> "  #{n} -- #{summary}" end)

    "no operator command #{inspect(name)}; the commands are:\n#{lines}"
  end

  @doc """
  Grants or revokes a platform role:

      bin/<release> eval 'Lagrange.Platform.Release.grant_role("person@example.com", "curator")'

  The audit event is written in the same transaction as the role.
  """
  @spec grant_role(String.t(), String.t()) :: :ok | no_return()
  def grant_role(email, role) do
    with_repo([:ash, :ecto_sql], fn ->
      email
      |> grant_role_message(role, Lagrange.Accounts.PlatformRoles.set(email, role))
      |> print()
    end)
  end

  @doc """
  The line a role change prints: `{:ok, line}` when the role was set,
  `{:error, line}` naming why it was not.
  """
  @spec grant_role_message(String.t(), String.t(), {:ok, struct()} | {:error, term()}) ::
          {:ok, String.t()} | {:error, String.t()}
  def grant_role_message(email, _role, {:ok, user}),
    do: {:ok, "accounts -- #{email} platform role is now #{inspect(user.platform_role)}"}

  def grant_role_message(_email, role, {:error, :unknown_role}) do
    names = Enum.join(Lagrange.Accounts.PlatformRoles.role_names(), ", ")
    {:error, "accounts -- unknown role #{inspect(role)}; one of: #{names}"}
  end

  def grant_role_message(email, _role, {:error, :no_such_user}),
    do: {:error, "accounts -- no user is registered as #{email}"}

  def grant_role_message(_email, _role, {:error, reason}),
    do: {:error, "accounts -- the role was not changed: #{inspect(reason)}"}

  @doc """
  Provisions the house tenant, the tenant operator work runs as, when there
  is none. Idempotent; `create_operator/1` also calls it.
  """
  @spec ensure_house_tenant() :: :ok | no_return()
  def ensure_house_tenant,
    do: operator_command(&Lagrange.Operators.Commands.ensure_house_tenant/0)

  @doc """
  Creates an operator by email and prints its single-use enrollment link.
  Takes no credential: the operator sets a password and a second factor
  through the link.
  """
  @spec create_operator(String.t()) :: :ok | no_return()
  def create_operator(email),
    do: operator_command(fn -> Lagrange.Operators.Commands.create(email) end)

  @doc "Disables an operator and revokes every token it holds."
  @spec disable_operator(String.t()) :: :ok | no_return()
  def disable_operator(email),
    do: operator_command(fn -> Lagrange.Operators.Commands.disable(email) end)

  @doc """
  Re-enables an operator and prints a new enrollment link, which also
  replaces a lost second factor.
  """
  @spec enable_operator(String.t()) :: :ok | no_return()
  def enable_operator(email),
    do: operator_command(fn -> Lagrange.Operators.Commands.enable(email) end)

  @doc """
  Runs an operator command through `run_operator/1`, prints its
  `{:ok, line}`, or prints its `{:error, line}` to stderr and halts with
  status 1.
  """
  @spec operator_command((-> {:ok, String.t()} | {:error, String.t()})) :: :ok | no_return()
  def operator_command(fun), do: fun |> run_operator() |> print()

  @doc """
  Runs `fun` with the repo and the platform's PubSub started, each unless
  already running, and returns its result. Nothing subscribes: the serving
  node never hears these broadcasts, and a live admin page re-reads its
  operator on its next event.
  """
  @spec run_operator((-> result)) :: result when result: term()
  def run_operator(fun) do
    with_repo([:ash, :ecto_sql, :phoenix_pubsub], fn ->
      pubsub = Lagrange.Platform.Config.pubsub()

      if Process.whereis(pubsub) == nil do
        {:ok, _} =
          Supervisor.start_link([{Phoenix.PubSub, name: pubsub}], strategy: :one_for_one)
      end

      fun.()
    end)
  end

  @doc """
  Runs `fun` with `repo/0` started on a pool of two, after starting each of
  `apps`, and stops the repo afterwards. A repo the application already
  started is used as it is and left running.
  """
  @spec with_repo([atom()], (-> result)) :: result when result: term()
  def with_repo(apps, fun) do
    load()
    for app <- apps, do: {:ok, _} = Application.ensure_all_started(app)

    case repo().start_link(pool_size: 2) do
      {:ok, pid} ->
        try do
          fun.()
        after
          Supervisor.stop(pid, :normal, 30_000)
        end

      {:error, {:already_started, _pid}} ->
        fun.()
    end
  end

  @doc "Joins seed names for a step's line; `(none)` when empty."
  @spec fmt([String.t()]) :: String.t()
  def fmt([]), do: "(none)"
  def fmt(names), do: names |> Enum.sort() |> Enum.join(", ")

  # A release starts no applications for `eval`; loading is enough to read
  # their configuration without starting the tree this runs before.
  defp load do
    Application.load(:lagrange_resource)

    with otp_app when is_atom(otp_app) <- repo().config()[:otp_app],
         do: load_tree([otp_app], MapSet.new())

    :ok
  end

  defp load_tree([], _seen), do: :ok

  defp load_tree([app | rest], seen) do
    if MapSet.member?(seen, app) do
      load_tree(rest, seen)
    else
      Application.load(app)
      load_tree(List.wrap(Application.spec(app, :applications)) ++ rest, MapSet.put(seen, app))
    end
  end

  defp start_postgrex do
    load()
    {:ok, _} = Application.ensure_all_started(:postgrex)
    repo().config()
  end

  defp print({:ok, line}), do: IO.puts(line)

  defp print({:error, line}) do
    IO.puts(:stderr, line)
    System.halt(1)
  end

  defp step(name, fun) do
    case fun.() do
      {:ok, lines} when is_list(lines) ->
        IO.puts("setup: #{name} ok -- #{Enum.join(lines, "; ")}")

      {:ok, detail} ->
        IO.puts("setup: #{name} ok -- #{detail}")

      {:skipped, why} ->
        IO.puts("setup: #{name} skipped -- #{why}")

      {:error, reason} ->
        fail(name, format_reason(reason))
    end
  rescue
    error -> fail(name, Exception.format(:error, error, __STACKTRACE__))
  end

  defp fail(name, reason) do
    IO.puts(:stderr, "setup: #{name} FAILED\n\n#{reason}")
    System.halt(1)
  end

  defp format_reason({:revoke_ineffective, message}), do: message
  defp format_reason(reason) when is_binary(reason), do: reason
  defp format_reason(%{__exception__: true} = error), do: Exception.message(error)
  defp format_reason(reason), do: inspect(reason, pretty: true)
end
