defmodule Lagrange.Platform.Release do
  use Boundary, top_level?: true, check: [in: false, out: false]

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

  require Logger

  alias Lagrange.Platform.Release.Database

  @type step :: {String.t(), (-> step_result())}
  @type step_result ::
          {:ok, String.t() | [String.t()]} | {:skipped, String.t()} | {:error, term()}

  @doc "The product's repo, the one `config :lagrange_resource, :repo` names (`platform/FR-004`)."
  @spec repo() :: module()
  defdelegate repo, to: Lagrange.Platform.Config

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
  names (`platform/FR-047`), with the repo started only for the run, calling
  `moves` before the first pending contraction
  (`Lagrange.Platform.Migrations.migrate_moving/4`), then switches row-level
  security on the tenant tables as configured (`platform/FR-078`).
  """
  @spec migrate((-> :ok | {:error, term()})) :: {:ok, [integer()]} | {:error, term()}
  def migrate(moves \\ fn -> :ok end) do
    load()

    {:ok, result, _apps} =
      Ecto.Migrator.with_repo(repo(), fn repo ->
        with {:ok, _} = done <-
               run_bounded(
                 repo,
                 &Lagrange.Platform.Migrations.migrate_moving(repo, nil, moves, dynamic_repo: &1)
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

  @doc "A `migrate/1` result as a step result."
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
    with otp_app when is_atom(otp_app) <- repo().config()[:otp_app], do: Application.load(otp_app)
    :ok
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
