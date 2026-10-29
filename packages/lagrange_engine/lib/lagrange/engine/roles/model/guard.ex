defmodule Lagrange.Engine.Roles.Model.Guard do
  @moduledoc """
  Refuses to boot when the delegated CLI backend cannot actually run here: a
  missing driver, storage root or executable is the deployment's fault, and
  would otherwise surface per run as an agent failure.

  `verify!/0` takes nothing: there is one backend. A deployment that still sets
  the `:backend` key is not refused; `verify_at_boot!/0` logs that it is ignored.

  ⚠️ The test suite runs this check only under `LAGRANGE_INTEGRATION_CLI=1`
  (`verify_at_boot?/0`): a node that will not launch an agent must not refuse
  over a binary.

  ## One check is about arithmetic

  `{:stage_ceiling_too_low, _, _, _}` asks whether a role's wall-clock ceiling
  (`Lagrange.Engine.Models.bounds/1`) leaves the driver's silence
  deadline room to expire first.

  ⚠️ A ceiling at or under the deadline renames the outcome: every wedged
  invocation would be recorded as `:stage_ceiling`. Every role is checked, not
  just the one this node is about to run.

  ## Every problem at once

  Every check runs and the message lists everything wrong, so one boot tells
  the operator all of it.
  """

  alias Lagrange.Engine.Role
  alias Lagrange.Engine.Roles.Model
  alias Lagrange.Engine.Harness
  alias Lagrange.Engine.Models
  alias Lagrange.Engine.Workspace

  @doc """
  Raises unless the delegated CLI can run on this node. Returns its kind
  otherwise.
  """
  @spec verify!() :: :delegated_cli
  def verify! do
    raise_on_problems()
    :delegated_cli
  end

  @doc """
  `verify!/0` when this node is expected to launch agents, and nothing when it
  is not. `Lagrange.Platform.Application.boot!/0` calls THIS one.

  ⚠️ The gate is here rather than inside `verify!/0`, which answers only
  whether this node can run the backend; a policy switch inside it would give
  one name two meanings.

  Returns `:skipped` when the check did not run, so a caller that wants to say
  so can.
  """
  @spec verify_at_boot!() :: :delegated_cli | :skipped
  def verify_at_boot! do
    if verify_at_boot?() do
      warn_retired_backend_key()
      backend = verify!()
      raise_on(version_problems())
      backend
    else
      :skipped
    end
  end

  @doc """
  The version floor's boot half: the binary this
  node resolved, asked what it is, once.

  ⚠️ The ONLY check here that runs the binary; `verify!/0` and `problems/0`
  never spawn a subprocess. `claude --version` exits 0 even where real
  invocations fail, which makes it useless for liveness and right for identity.

  A binary that will not say its version is BELOW the floor: the releases that
  do not forward a sub-agent's text are the ones that do not report a version.
  """
  @spec version_problems() :: [{:cli_below_version_floor, String.t(), String.t()}]
  def version_problems do
    if Harness.meets_version_floor?() do
      []
    else
      [
        {:cli_below_version_floor, Harness.version(), Harness.version_floor()}
      ]
    end
  end

  @doc """
  Whether this node is expected to launch agents, and so whether boot should
  refuse when it cannot.

  A deployment fact, not an environment check: "will anything on this node ask
  the backend to run?" is something a node knows and an environment name only
  correlates with.

  Defaults to whether any pipeline is registered, so a deployment with
  pipelines that says nothing refuses to boot without a usable backend, and
  one with none boots. Only `config/test.exs` turns it off, and only when the
  run has not asked for the CLI tier. `:integration_cli` tests still need the
  binary.
  """
  @spec verify_at_boot?() :: boolean()
  def verify_at_boot? do
    :lagrange_engine
    |> Lagrange.Config.get_env(Model, [])
    |> Keyword.get_lazy(:verify_at_boot?, fn -> Lagrange.Engine.Pipelines.names() != [] end)
  end

  defp raise_on_problems, do: raise_on(problems())

  defp raise_on(problems) do
    case problems do
      [] ->
        :delegated_cli

      problems ->
        raise """
        D82: Lagrange.Engine.Roles.Model is configured for the :delegated_cli backend, \
        and this node cannot run it.

        #{Enum.map_join(problems, "\n\n", &explain/1)}

        This refuses to boot. There is no other backend to fall back to: reaching
        Anthropic over HTTPS with a separately configured key was removed
        outright (028-FR-011, D82 ruling 1), so a node that cannot launch the
        CLI cannot run agents at all. Fix one of the above.
        """
    end
  end

  @doc """
  What stops `:delegated_cli` from launching here, as a list of named problems.

  Empty means the backend can launch. Exposed so a diagnostic can ask without
  raising, and so the test suite can assert on the names rather than on prose.
  """
  @spec problems() :: [
          :no_delegated_driver
          | {:storage_root, term()}
          | {:command_not_found, String.t()}
          | {:stage_ceiling_too_low, atom(), pos_integer(), pos_integer()}
        ]
  def problems do
    Enum.reject([driver_problem(), storage_problem(), command_problem()], &is_nil/1) ++
      stage_ceiling_problems()
  end

  defp driver_problem do
    if is_nil(Harness.driver()), do: :no_delegated_driver
  end

  # ⚠️ Asked through `run_path/1`, the resolver the launch itself uses, so the
  # check cannot pass while the launch refuses. It creates nothing.
  defp storage_problem do
    case Workspace.run_path(%{tenant_ref: "boot-check", run_ref: "boot-check"}) do
      {:ok, _path} -> nil
      {:error, reason} -> {:storage_root, reason}
    end
  end

  # `System.find_executable/1` performs a PATH lookup and a stat. It does not
  # run the binary, and nothing in this module ever does -- a guard that
  # launched the CLI to prove the CLI launches would bill a model call at every
  # boot.
  defp command_problem do
    command = Harness.command()

    if is_nil(System.find_executable(command)), do: {:command_not_found, command}
  end

  # ⚠️ Both numbers are read, never one derived from the other: what is under
  # test is their order.
  defp stage_ceiling_problems do
    deadline = Models.silence_ms()

    Enum.flat_map(Role.values(), fn role ->
      ceiling = Models.bounds(role).ceiling_ms

      if ceiling <= deadline,
        do: [{:stage_ceiling_too_low, role, ceiling, deadline}],
        else: []
    end)
  end

  defp explain(:no_delegated_driver) do
    """
      * No delegated driver is wired, so the backend has nothing to launch through.

        Name the driver module:

            config :lagrange_engine, Lagrange.Engine.Roles.Model,
              delegated_driver: Lagrange.ModelAccess.Cli
    """
  end

  defp explain({:storage_root, :storage_root_not_configured}) do
    """
      * No tenant storage root is configured, so no run has a directory to work in
        and the CLI cannot be confined to one.

        Set `config :lagrange_storage, Lagrange.Storage.Filesystem, root:` to an
        ABSOLUTE path this node may write.
        Every run's files land under <root>/<tenant>/<run>, so it must be a
        directory whose contents this deployment is willing to treat as tenant
        data. config/dev.exs supplies a repository-local default; there is
        deliberately none in config/config.exs, because a shared default would
        segment no tenant from any other while appearing to.
    """
  end

  defp explain({:storage_root, {:storage_root_not_absolute, root}}) do
    """
      * The tenant storage root #{inspect(root)} is not an absolute path.

        Set `config :lagrange_storage, Lagrange.Storage.Filesystem, root:` to an
        absolute path. A relative root would resolve against whatever directory
        the node happened to start in.
    """
  end

  defp explain({:storage_root, other}) do
    """
      * The tenant storage root is unusable: #{inspect(other)}.

        Set `config :lagrange_storage, Lagrange.Storage.Filesystem, root:` to an
        absolute path this node may write.
    """
  end

  defp explain({:command_not_found, command}) do
    """
      * The agent CLI executable #{inspect(command)} is not on this node's PATH.

        Install the Claude Code CLI so that `#{command}` resolves, or name the
        binary this deployment actually has:

            config :lagrange_model_access, Lagrange.ModelAccess.Backend.DelegatedCli,
              command: "/absolute/path/to/#{command}"

        ⚠️ PATH is read from the environment this node was STARTED with. A shell
        where `which #{command}` succeeds is not evidence for a service started
        by a supervisor with a different environment.
    """
  end

  defp explain({:cli_below_version_floor, reported, minimum}) do
    """
      * The agent CLI on this node reports #{describe_version(reported)}, and this
        platform needs #{minimum} or newer.

        Below that version the child does not forward what a sub-agent says, so
        a run's transcript is quieter than the run was with nothing recording
        that anything is missing (model-access/FR-014). Update the CLI, or name
        a binary this deployment has at or above the floor:

            config :lagrange_model_access, Lagrange.ModelAccess.Backend.DelegatedCli,
              command: "/absolute/path/to/claude"

        ⚠️ A CLI that will not report a version is treated as below the floor.
        The releases that do not forward sub-agent text are the ones with no
        version to report, so "did not say" and "too old" are one population.
    """
  end

  defp explain({:stage_ceiling_too_low, role, ceiling, deadline}) do
    """
      * The :#{role} role's wall-clock ceiling of #{ceiling} ms is not above the
        delegated driver's no-output deadline of #{deadline} ms, so this node would
        give up on invocations the driver is still waiting for.

        That is not a slow node; it is a caller with a shorter opinion than the
        thing it is calling. A stage killed this way terminates a run whose work
        is still succeeding -- and records it as :stage_ceiling, which tells an
        operator to raise a setting when the fact may be a wedged invocation.

        Raise the ceiling above the deadline:

            config :lagrange_model_access, Lagrange.ModelAccess.Bounds,
              stage_ceiling_ms: [#{role}: #{deadline * 4}]

        ⚠️ Lowering the driver's own deadline is NOT the fix here. It would
        satisfy the ordering by making the platform less patient with a silent
        harness, which is a different decision with its own consequences --
        see Lagrange.ModelAccess.Bounds.no_output_deadline_ms/0.
    """
  end

  defp describe_version(:unknown), do: "no version at all"
  defp describe_version(version), do: version
  # Read only to say it is ignored: refusing to boot over a setting that cannot
  # select anything would stop a working node and protect nothing.
  defp warn_retired_backend_key do
    if Keyword.has_key?(Lagrange.Config.get_env(:lagrange_engine, Model, []), :backend) do
      require Logger

      Logger.warning(
        "agents: config :lagrange_engine, #{inspect(Model)}, :backend is retired and ignored; " <>
          "the delegated CLI is the only backend"
      )
    end

    :ok
  end
end
