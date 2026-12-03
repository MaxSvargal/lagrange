defmodule Lagrange.AdvisoryLock do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  A Postgres transaction-scoped advisory lock: the one lock every node of the
  platform already shares. It belongs to no domain; each caller brings its own
  namespace and its own resource to open the transaction on.

  Callers: hosting (a repair of one sandbox, the open host requests of one
  project), the design product (openings on one conversation or one variant,
  the next template position),
  `Lagrange.Tenancy.Changes.LockHouse` (the house tenant's provisioning).

  ## ⚠️ `pg_advisory_xact_lock`, unless the work is slow

  The transaction-scoped lock is released by the commit or the rollback,
  including the rollback a raise produces. `with_session_lock/3` is for work
  that takes longer than a transaction should stay open (`sandbox/FR-259`):
  it unlocks in an `after`, and a process that dies holding it has its
  connection disconnected by `DBConnection`, which releases the lock.

  A caller already inside a transaction gets Ecto's nested one, and the lock is
  then held to the outermost commit.

  ## The key

  Postgres's two-argument `pg_advisory_xact_lock` takes two 32-bit integers. The first is a constant
  namespace the caller owns, so an id can never collide with an unrelated lock
  taken against the same database. The second is the id hashed into that
  space -- ids are UUIDs and do not fit.

  ⚠️ `:erlang.phash2/2` is stable across nodes and releases for a binary, so two
  nodes locking the same id compute the same key.
  """
  @moduledoc tier: :public

  @typedoc "The caller's namespace and the id it locks."
  @type lock :: {integer(), String.t()}

  @doc """
  Runs `fun` holding `lock`, inside an `Ash.transact/3` on `resource`.

  Returns what `fun` returned. A rollback is returned as `{:error, reason}`.
  `opts` are `Ash.transact/3`'s (`:timeout`).

  ⚠️ `Ash.transact/3`, not `Repo.transaction/2`: work inside that writes
  through Ash actions has its notifications sent after the commit, and nested
  in an action's transaction they join that action's queue.

  ⚠️ `{:done, value}`, never `fun`'s value bare. `Ash.transact/3` rolls back on
  an `{:error, _}` result, and a caller may return one after writing the
  evidence of why. Wrapped, the transaction commits whatever `fun` returned. A
  raise still rolls back and re-raises.
  """
  @spec with_lock(Ash.Resource.t(), lock(), (-> result), keyword()) ::
          result | {:error, term()}
        when result: term()
  def with_lock(resource, {namespace, id}, fun, opts \\ [])
      when is_atom(resource) and is_integer(namespace) and is_binary(id) and
             is_function(fun, 0) do
    result =
      Ash.transact(
        resource,
        fn ->
          lock!(namespace, id)
          {:done, fun.()}
        end,
        opts
      )

    case result do
      {:ok, {:done, value}} -> value
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Runs `fun` holding `lock` as a session-level lock on one checked-out
  connection, with no transaction opened, and returns what `fun` returned.
  `opts`: `timeout`, how long the lock wait and `fun` together may hold the
  connection, in milliseconds (15 s); a lock not taken within it is
  `{:error, :lock_timeout}`.
  """
  @spec with_session_lock(lock(), (-> result), keyword()) :: result | {:error, :lock_timeout}
        when result: term()
  def with_session_lock({namespace, id}, fun, opts \\ [])
      when is_integer(namespace) and is_binary(id) and is_function(fun, 0) do
    repo = Lagrange.Resource.repo()
    args = [namespace, key(id)]
    timeout = Keyword.get(opts, :timeout, 15_000)

    repo.checkout(
      fn ->
        case repo.query("SELECT pg_advisory_lock($1, $2)", args, timeout: timeout) do
          {:ok, _locked} ->
            try do
              fun.()
            after
              repo.query("SELECT pg_advisory_unlock($1, $2)", args)
            end

          {:error, _timeout} ->
            {:error, :lock_timeout}
        end
      end,
      timeout: timeout
    )
  end

  @doc """
  `with_session_lock/3` that does not wait: `{:error, :locked}` when another
  session holds `lock`. `opts`: `timeout`, how long `fun` may hold the
  connection, in milliseconds (15 s).
  """
  @spec try_with_session_lock(lock(), (-> result), keyword()) :: result | {:error, :locked}
        when result: term()
  def try_with_session_lock({namespace, id}, fun, opts \\ [])
      when is_integer(namespace) and is_binary(id) and is_function(fun, 0) do
    repo = Lagrange.Resource.repo()
    args = [namespace, key(id)]

    repo.checkout(
      fn ->
        case repo.query!("SELECT pg_try_advisory_lock($1, $2)", args) do
          %{rows: [[true]]} ->
            try do
              fun.()
            after
              repo.query("SELECT pg_advisory_unlock($1, $2)", args)
            end

          %{rows: [[false]]} ->
            {:error, :locked}
        end
      end,
      timeout: Keyword.get(opts, :timeout, 15_000)
    )
  end

  @doc """
  Takes the lock inside the transaction the caller is already in, and holds it
  to that transaction's end. For a change running in an action's
  `before_action`, whose transaction the action opened.
  """
  @spec lock!(integer(), String.t()) :: :ok
  def lock!(namespace, id) when is_integer(namespace) and is_binary(id) do
    Lagrange.Resource.repo().query!("SELECT pg_advisory_xact_lock($1, $2)", [namespace, key(id)])
    :ok
  end

  @doc """
  The second lock key for an id, exposed so a test can take the same lock from
  another connection without restating the hash.
  """
  @spec key(String.t()) :: non_neg_integer()
  def key(id) when is_binary(id), do: :erlang.phash2(id, 2_147_483_647)
end
