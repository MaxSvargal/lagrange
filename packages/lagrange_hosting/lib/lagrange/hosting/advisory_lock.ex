defmodule Lagrange.Hosting.AdvisoryLock do
  @moduledoc """
  Serializes a repair of one sandbox across every node, by the only lock the
  platform already shares: Postgres.

  ## Why a lock exists here at all

  The repair ladder's rebuild rung is destroy-then-provision, and nothing in
  the resource stops two callers entering it at once: `mark_starting` accepts
  no attributes and carries no transition guard, so two requests that both read
  `:absent` both proceed. One of them then destroys the compute the other has
  just built.

  The loser of the race does not wait and retry. It blocks on the lock, and
  when it gets it re-reads `ExSandbox.Mechanism.status/1` inside the lock and
  finds `:running` -- so it takes the no-op rung and runs its command. No
  backoff, no second repair.

  ## A repair holds a session lock, with no transaction open

  A start or rebuild takes minutes, so `with_sandbox/2` holds
  `Lagrange.AdvisoryLock.with_session_lock/3` rather than a transaction
  (`sandbox/FR-259`): the work's own writes commit as they go and no snapshot
  is held. The lock is released when the work returns or raises, or when its
  process dies and `DBConnection` drops the connection.

  `with_project/2` and `with_environment/2` stay transaction-scoped: short,
  and nested in an action's transaction.

  ## The key

  The two-key `pg_advisory_xact_lock` takes two 32-bit integers. The first is a constant
  that namespaces this platform's locks, so a sandbox id can never collide with
  an unrelated advisory lock taken elsewhere against the same database. The
  second is the sandbox record id hashed into that space -- the id is a UUID and
  does not fit.

  ⚠️ `:erlang.phash2/2` is stable across nodes only for plain terms, so this
  hashes the id, never the record: two nodes must compute the same key.
  """

  # Arbitrary, fixed, and the product's. Changing it makes running nodes stop
  # excluding each other during the rollout, so it is a constant rather than
  # configuration.
  @namespace 0x4158_4E00
  @project_namespace 0x4158_4E01
  @environment_namespace 0x4158_4E02

  # The longest a repair waits for another repair of its sandbox, how long a
  # restart may hold its sandbox, and the transaction bound of the project
  # and environment locks.
  @transaction_timeout_ms 120_000

  @doc """
  Runs `fun` holding this sandbox's advisory lock, with no transaction open.

  Returns what `fun` returned, or `{:error, :lock_timeout}` when another
  repair held the lock past two minutes.
  """
  @spec with_sandbox(String.t(), (-> result)) :: result | {:error, term()} when result: term()
  def with_sandbox(sandbox_id, fun) when is_binary(sandbox_id) and is_function(fun, 0),
    do:
      Lagrange.AdvisoryLock.with_session_lock({@namespace, sandbox_id}, fun,
        timeout: @transaction_timeout_ms
      )

  @doc """
  `with_sandbox/2` that does not wait: `{:error, :locked}` while a repair or a
  publish holds the sandbox (`sandbox/FR-284`).
  """
  @spec try_with_sandbox(String.t(), (-> result)) :: result | {:error, :locked}
        when result: term()
  def try_with_sandbox(sandbox_id, fun) when is_binary(sandbox_id) and is_function(fun, 0),
    do:
      Lagrange.AdvisoryLock.try_with_session_lock({@namespace, sandbox_id}, fun,
        timeout: @transaction_timeout_ms
      )

  @doc """
  Runs `fun` holding one project's lock, inside a transaction: the writers
  of a project's `Lagrange.Hosting.HostRequest` rows, so the open cap of 100 is
  counted by one of them at a time. A namespace of its own, so a project id
  can never contend with a sandbox id.
  """
  @spec with_project(String.t(), (-> result)) :: result | {:error, term()} when result: term()
  def with_project(project_ref, fun) when is_binary(project_ref) and is_function(fun, 0),
    do: with_lock(@project_namespace, project_ref, fun)

  @doc """
  Runs `fun` holding one environment's lock, inside a transaction: the
  admission of a deployment into it, so two publish jobs never both admit one.
  """
  @spec with_environment(String.t(), (-> result)) :: result | {:error, term()}
        when result: term()
  def with_environment(environment_ref, fun)
      when is_binary(environment_ref) and is_function(fun, 0),
      do: with_lock(@environment_namespace, environment_ref, fun)

  # The lock itself is `Lagrange.AdvisoryLock`.
  #
  # ⚠️ The transaction is opened on `SandboxRecord`, so the repair's Ash
  # notifications go out after the commit (or join the enclosing action's
  # queue when nested, as `with_project/2` from `HostRequest` is).
  #
  # A failed repair returns `{:error, _}` after writing why: the row marked
  # `failed` and its operation record. `Lagrange.AdvisoryLock.with_lock/4`
  # commits whatever `fun` returned.
  defp with_lock(namespace, id, fun) do
    Lagrange.AdvisoryLock.with_lock(
      Lagrange.Hosting.SandboxRecord,
      {namespace, id},
      fun,
      timeout: @transaction_timeout_ms
    )
  end

  @doc """
  The second lock key for a sandbox id, exposed so a test can take the same
  lock from another connection without restating the hash.
  """
  @spec key(String.t()) :: non_neg_integer()
  defdelegate key(sandbox_id), to: Lagrange.AdvisoryLock

  @doc """
  The namespace both keys share.
  """
  @spec namespace() :: integer()
  def namespace, do: @namespace
end
