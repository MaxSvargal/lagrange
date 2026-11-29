defmodule Lagrange.Hosting.Publish.Candidate do
  @moduledoc """
  The new version of a published application, built and started beside the
  one that serves.

  `Lagrange.Hosting.Workers.DeploymentWorker` owns the order of the phases. This module
  owns what each phase does to a slot: seeding its build, asking where it
  answers, moving traffic to it, and the one-time adoption of an instance
  that still serves from the workspace root.

  A mechanism without `address/2` publishes one port, so nothing here
  applies to it and the worker publishes in place.
  """

  alias Lagrange.Hosting.Probe
  alias Lagrange.Hosting.Routing.CaddyReconciler
  alias Lagrange.Hosting
  alias Lagrange.Hosting.Beam.Links
  alias Lagrange.Hosting.MaterializedApp
  alias Lagrange.Hosting.Slots
  alias Lagrange.Storage.Repository

  require Logger

  # How long the root instance gets to answer before adoption decides nothing
  # is serving there. A live root answers at once; this is not a boot wait.
  @root_deadline 5_000

  @doc "Whether `mechanism` can reach a slot other than the one on `service_port`."
  @spec slotted?(module()) :: boolean()
  def slotted?(mechanism) do
    Code.ensure_loaded(mechanism)
    function_exported?(mechanism, :address, 2)
  end

  @doc "Where `slot`'s application answers from this host, or `nil`."
  @spec address(module(), struct(), Slots.serving()) :: {:ok, String.t() | nil} | {:error, term()}
  def address(mechanism, record, slot) do
    sandbox = Slots.sandbox(record)

    Links.address(
      sandbox.id,
      ExSandbox.address(mechanism, sandbox, Slots.port(slot, record.service_port))
    )
  end

  @doc """
  The sandbox, with a forward for slot `b`'s port, and whether the publish can
  use slots at all.

  A sandbox with only one forward is restarted once to gain the second. One
  that still has none after that publishes in place: the person gets a
  slower publish, never a refused one.
  """
  @spec forwarded(module(), struct()) :: {:ok, struct(), boolean()} | {:error, term()}
  def forwarded(mechanism, record) do
    cond do
      not slotted?(mechanism) -> {:ok, record, false}
      forwarded?(mechanism, record) -> {:ok, record, true}
      true -> restarted(mechanism, record)
    end
  end

  defp forwarded?(mechanism, record) do
    match?({:ok, address} when is_binary(address), address(mechanism, record, "b"))
  end

  defp restarted(mechanism, record) do
    Logger.warning("sandbox #{record.id} has no forward for slot b, so it restarts once")

    with {:ok, stopped} <- Hosting.stop_sandbox(record),
         {:ok, started} <- Hosting.start_sandbox(stopped) do
      {:ok, started, forwarded?(mechanism, started)}
    end
  end

  @doc """
  The slot serving the workspace at host path `root`, after adopting a root
  instance into slot `b` when one still serves.

  Adoption runs before anything is published into the root, so the instance
  it copies is the one visitors see. A root that does not answer serves
  nobody, and is left for the publish's own switch to stop.

  An adoption that fails stops slot `b` and fails, with the root still
  serving.
  """
  @spec adopt(module(), struct(), String.t(), keyword()) ::
          {:ok, Slots.serving()} | {:error, {:adopt, String.t()}}
  def adopt(mechanism, record, root, opts \\ []) do
    with :root <- Slots.serving(root),
         {:ok, head} <- Repository.head(root),
         :ok <- Probe.serves(record.address, ["/"], deadline: @root_deadline) do
      adopt_root(mechanism, record, root, head, opts)
    else
      slot when slot in ["a", "b"] -> {:ok, slot}
      {:error, _nothing_serving} -> {:ok, :root}
    end
  end

  defp adopt_root(mechanism, record, root, head, opts) do
    with {:ok, _sha} <- Slots.checkout(root, "b", head),
         :ok <- seed(record, :reload, :root, "b"),
         :ok <- MaterializedApp.stop(record, "b"),
         :ok <- MaterializedApp.start(record, "b"),
         {:ok, address} <- address(mechanism, record, "b"),
         :ok <- Probe.serves(address, ["/"], opts),
         {:ok, _moved, confirmation} <- switch(record, root, "b", address) do
      stop_previous(record, :root, confirmation)
      {:ok, "b"}
    else
      failure ->
        _ = MaterializedApp.stop(record, "b")

        {:error,
         {:adopt,
          "the running version could not be moved into slot b, so it keeps serving " <>
            "from the workspace: #{inspect(failure)}"}}
    end
  end

  @doc "Runs `seed_script/3` for `tier` from the `serving` slot into `slot`."
  @spec seed(struct(), atom(), Slots.serving(), Slots.slot()) :: :ok | {:error, term()}
  def seed(record, tier, serving, slot) do
    script = seed_script(tier, Slots.dir(serving), Slots.dir(slot))

    case Hosting.execute_in_sandbox(record, {"sh", ["-c", script]}, timeout: 600_000) do
      {:ok, %{exit_status: 0}} -> :ok
      {:ok, %{exit_status: status, stderr: stderr}} -> {:error, {:seed, status, stderr}}
      {:error, reason} -> {:error, {:seed, reason}}
    end
  end

  @doc """
  The shell that gives the candidate in `to` its starting build, copied from
  the serving slot in `from`.

  - `:reload` copies `_build` and `deps`, so only changed modules compile.
    A compiled project copied to a new path recompiles its own one file and
    none of its deps.
  - `:restart` copies the same, then drops the app's own `_build` lib, so the
    app compiles whole against deps that are already built.
  - `:replace` removes both. The prebuilt set seeds it when the lock matches.

  Always exits 0. A copy that failed means a slower compile, not a broken one.
  """
  @spec seed_script(atom(), String.t(), String.t()) :: String.t()
  def seed_script(:reload, from, to) do
    "rm -rf #{q(to)}/_build #{q(to)}/deps; mkdir -p #{q(to)}; " <>
      "if [ -d #{q(from)}/_build ]; then cp -a #{q(from)}/_build #{q(to)}/_build; fi; " <>
      "if [ -d #{q(from)}/deps ]; then cp -a #{q(from)}/deps #{q(to)}/deps; fi; exit 0"
  end

  def seed_script(:restart, from, to) do
    String.replace_suffix(seed_script(:reload, from, to), "exit 0", "") <>
      "app=$(sed -n 's/.*app: :\\([a-z0-9_]*\\).*/\\1/p' #{q(to)}/mix.exs 2>/dev/null | head -n 1); " <>
      "if [ -n \"$app\" ]; then rm -rf #{q(to)}/_build/*/lib/$app; fi; exit 0"
  end

  def seed_script(:replace, _from, to), do: "rm -rf #{q(to)}/_build #{q(to)}/deps; exit 0"

  defp q(path), do: "'" <> String.replace(path, "'", "'\\''") <> "'"

  @doc """
  Moves traffic to `slot` (`:move_serving_address`): the serving file,
  then the recorded address, then the routes.

  The routes are reconciled for every tier, and the third element is what
  the router said about it: `:ok`, `{:unconfirmed, reason}` or `:no_router`.
  None of them fails the switch. A router that is not running here is
  tolerated: a staging publish on a developer's machine needs none.
  """
  @spec switch(struct(), String.t(), Slots.slot(), String.t()) ::
          {:ok, struct(), :ok | {:unconfirmed, term()} | :no_router} | {:error, term()}
  def switch(record, root, slot, address) do
    with :ok <- Slots.serve(root, slot),
         {:ok, moved} <-
           Ash.update(record, %{address: address, mechanism_ref: record.mechanism_ref},
             action: :mark_running,
             authorize?: false
           ) do
      {:ok, moved, reconcile(record)}
    end
  end

  @doc """
  Stops the instance in `previous` once traffic has left it, which is when
  the router confirmed the move or no router runs here.

  ⚠️ An unconfirmed move leaves it running. The hostname's route may still
  name it until the next pass, and a stopped instance there is a hostname
  answered by nothing. The next publish into that slot stops it before
  starting its own candidate, so the cost is memory until then.
  """
  @spec stop_previous(struct(), Slots.serving(), :ok | {:unconfirmed, term()} | :no_router) ::
          :ok | {:error, term()}
  def stop_previous(record, previous, confirmation) when confirmation in [:ok, :no_router],
    do: MaterializedApp.stop(record, previous)

  def stop_previous(record, previous, {:unconfirmed, _reason}) do
    Logger.warning(
      "sandbox #{record.id}: the instance in #{inspect(previous)} keeps running until the " <>
        "route move is confirmed; the next publish into that slot stops it"
    )

    :ok
  end

  defp reconcile(record) do
    case CaddyReconciler.confirm() do
      {:unconfirmed, reason} = unconfirmed ->
        Logger.warning(
          "sandbox #{record.id}: the route reconcile was not confirmed " <>
            "(#{inspect(reason)}); the next reconcile pass carries it"
        )

        unconfirmed

      confirmed_or_no_router ->
        confirmed_or_no_router
    end
  end
end
