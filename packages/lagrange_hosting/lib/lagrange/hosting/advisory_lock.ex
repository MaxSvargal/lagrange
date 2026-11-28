defmodule Lagrange.Hosting.AdvisoryLock do
  @moduledoc """
  Serializes a repair of one sandbox across every node, by the only lock the
  platform already shares: Postgres.

  Two callers that both read `:absent` would both enter the rebuild rung,
  destroy-then-provision; the loser blocks on the lock, re-reads
  `ExSandbox.Mechanism.status/1` inside it, finds `:running` and takes the no-op rung.

  A repair holds `Lagrange.AdvisoryLock.with_session_lock/3`, not a transaction
  (`sandbox/FR-259`), released when the work returns or raises or its process dies.
  `with_project/2` and `with_environment/2` stay transaction-scoped.

  The key is a constant namespace and the sandbox record id hashed into 32 bits.
  ⚠️ `:erlang.phash2/2` is stable across nodes only for plain terms, so this hashes
  the id, never the record.
  """

  # Arbitrary, fixed, and the product's. Changing it makes running nodes stop
  # excluding each other during the rollout, so it is a constant rather than
  # configuration.
  @namespace 0x4158_4E00
  @project_namespace 0x4158_4E01
  @environment_namespace 0x4158_4E02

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

  # ⚠️ The transaction is opened on `SandboxRecord`, so the repair's Ash notifications go
  # out after the commit, or join the enclosing action's queue when nested.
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
