defmodule Lagrange.Engine.Roles.Model.HarnessAccount do
  @moduledoc false

  # What the harness said about the invocation this process just made, held
  # until `Lagrange.Engine.Roles.Base.run/1` takes it and hands it back to its
  # caller (`agents`: *"A run's ending records what the harness said about
  # it"*). Reachable only from `Lagrange.Engine.Roles.*`.
  #
  # The process dictionary, because the account belongs to one invocation by
  # one process: `run/1` takes it in the supervised task that made the model
  # call, and the worker passes it on as an argument. An `Run` column
  # would be a stale second copy; an ETS row would outlive the invocation.
  #
  # `take/0`, never `get/0`: an agent process runs every stage of its run, so
  # an account left behind would be reported by the next stage as its own.

  @key {__MODULE__, :account}

  @doc """
  Records the account of the invocation that just returned.

  `nil` is a legitimate value -- an invocation whose harness produced no
  terminal line has nothing to say -- and it still overwrites, so a later
  transition cannot carry an earlier call's account.
  """
  @spec put(map() | nil) :: :ok
  def put(account) when is_map(account) or is_nil(account) do
    Process.put(@key, account)
    :ok
  end

  @doc """
  The account of the last invocation in this process, removing it.

  `nil` when this process made no invocation, when the harness gave no terminal
  line, or when something already took it.
  """
  @spec take() :: map() | nil
  def take, do: Process.delete(@key)
end
