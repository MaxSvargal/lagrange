defmodule Lagrange.Storage.Repository.Guard do
  @moduledoc """
  Refuses to boot when this node cannot run git.

  A workspace is a git repository and a materialization a merge onto a
  generated baseline; a node without git can make neither, and a history-less
  workspace could not be merged into later. `Lagrange.Storage.Extension` runs
  it as a boot check, before a database connection opens (`platform/FR-068`).
  As a child, for a product that still lists it, it returns `:ignore` when
  satisfied.

  ⚠️ Off in `:test` unless `config/test.exs`'s switch asks for it; off does not
  make git optional for `Lagrange.Storage.Repository`'s tests, which shell out.
  """
  @moduledoc tier: :public

  alias Lagrange.Storage.Repository

  @doc false
  def child_spec(opts) do
    %{
      id: __MODULE__,
      start: {__MODULE__, :start_link, [opts]},
      type: :worker,
      restart: :temporary
    }
  end

  @doc """
  The supervision-tree entry point. `:ignore` when git is runnable here or the
  check was not asked for; a raise naming the remedy otherwise.
  """
  @spec start_link(keyword()) :: :ignore
  def start_link(_opts \\ []) do
    _ = verify_at_boot!()
    :ignore
  end

  @doc """
  `verify!/0` when this node is expected to touch a workspace, and nothing when
  it is not.

  Returns `:skipped` when the check did not run, so a caller that wants to say
  so can.
  """
  @spec verify_at_boot!() :: :ok | :skipped
  def verify_at_boot! do
    if verify_at_boot?(), do: verify!(), else: :skipped
  end

  @doc """
  Raises unless git is runnable on this node.

  ⚠️ The gate is in `verify_at_boot!/0` rather than here, for the reason
  `Model.Guard` records: this function answers one question -- can this node run
  git -- and the test that asks it expects a raise. Folding a policy switch in
  would leave the module with two meanings under one name.
  """
  @spec verify!() :: :ok
  def verify! do
    case Repository.check_available() do
      :ok ->
        :ok

      {:error, {:git_unavailable, remedy}} ->
        raise """
        Lagrange.Storage.Repository cannot run git on this node, and a workspace is \
        a git repository.

        Every workspace this platform creates is initialised as a repository, \
        and every materialization lands as a merge onto a generated baseline \
        (edit-the-project-as-source D5). Neither is possible here.

        Install it:

            #{remedy}

        This refuses to boot rather than failing at the first materialization, \
        because a materialization that skipped the history would leave a \
        workspace the next one cannot merge into.

        A node that will never touch a workspace can turn this off with:

            config :lagrange_storage, #{inspect(__MODULE__)}, verify_at_boot?: false

        `config/test.exs` does exactly that unless its switch says \
        the run means to use git.
        """
    end
  end

  @doc """
  Whether this node is expected to touch a workspace, and so whether boot should
  refuse when it cannot.

  Defaults to TRUE, so every deployment that says nothing keeps refusing to boot
  without git.
  """
  @spec verify_at_boot?() :: boolean()
  def verify_at_boot? do
    :lagrange_storage
    |> Lagrange.Config.moved_env(__MODULE__, [])
    |> Keyword.get(:verify_at_boot?, true)
  end
end
