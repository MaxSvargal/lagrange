defmodule Lagrange.Storage.Repository.Guard do
  @moduledoc """
  Refuses to boot when this node cannot run git.

  ## Why boot, and not the first materialization

  A workspace is a git repository, and a materialization is a merge onto a
  generated baseline. A node without git cannot make either. It *could* be left
  to fail at the first write -- and it would fail loudly, because
  `Lagrange.Storage.Repository` refuses rather than degrades -- but that failure
  arrives as *this run broke*, which is the wrong sentence. Nobody's run is
  broken; the deployment is missing a binary. Boot is the honest time to say
  so, and it is the same argument the engine's model guard records for
  the agent CLI.

  The stronger half: a platform that materialized without a history
  would produce workspaces the *next* materialization cannot merge into. The
  degraded mode is the bug, deferred.

  ## A child rather than a call before the children

  The model guard is called from the host's application start before the child list
  is built. This is a child instead, and the difference is
  worth one sentence: a child is a thing a test can start on its own, with the
  arguments the tree gives it, without standing up a second application. It
  returns `:ignore` when it is satisfied, so nothing is left running -- the
  check is a question asked once, not a process.

  Its position in the child list matters: it is FIRST, ahead of the repo.
  A deployment missing git should be told that, not told it after a database
  connection has been established and torn down again.

  ## ⚠️ Off in `:test` unless the run asks, and that is a measured decision

  Recorded in `config/test.exs`: with `Model.Guard`'s equivalent check asked of
  every node, `docker/isolation.sh` dies in `mix ecto.setup` over a
  binary it does not use, and a suite whose whole subject is containment
  reports no census and no gates at all. The same check for git would cause
  the same outage on any image that ships without it.

  So `config/test.exs` gates this on `AXONN_INTEGRATION_GIT=1`, exactly as it
  gates the CLI check on `LAGRANGE_INTEGRATION_CLI=1`. Every other deployment
  defaults to on.

  ⚠️ **Off does not make git optional for tests that need it**:
  `Lagrange.Storage.Repository`'s tests shell out to git and fail without it.

  The switch only spares a run that never touches a workspace from dying at
  boot.
  """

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

            config :lagrange_platform, #{inspect(__MODULE__)}, verify_at_boot?: false

        `config/test.exs` does exactly that unless AXONN_INTEGRATION_GIT=1 says \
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
    :lagrange_platform
    |> Lagrange.Config.get_env(__MODULE__, [])
    |> Keyword.get(:verify_at_boot?, true)
  end
end
