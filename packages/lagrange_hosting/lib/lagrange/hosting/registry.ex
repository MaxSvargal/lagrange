defmodule Lagrange.Hosting.Registry do
  @moduledoc """
  Resolves an environment's `target_stack` to a mechanism module.

  A behaviour plus a configuration map, so adding a stack is a new module
  and a new config entry rather than an edit to orchestration.
  `Lagrange.Hosting.MechanismRegistryTest` asserts every configured module
  exports every required callback, derived from the behaviour so the count
  never goes stale.

  There is deliberately no default mechanism: a fallback would run tenant
  code under an isolation model nobody chose, and it would do so silently,
  since a working sandbox looks the same whichever mechanism produced it.
  An unknown stack raises, naming the stack.

  `config :lagrange_hosting, :sandbox_mechanisms` maps stack identifiers to mechanism
  names (`:beam`, `:gateway`, `:docker`) or modules, from `LAGRANGE_SANDBOX_MECHANISMS`
  through the name table. Unset is `%{}`: nothing is registered,
  including on macOS, where nothing can run tenant code.

  Registration is environment-driven, not capability-driven: it says a
  deployment intends to run a stack, while a mechanism's
  `required_capabilities/0` says a host can enforce it and already refuses
  to launch, naming the missing capability, when it cannot. A
  capability-shaped map would replace that refusal with an unhelpful "no
  mechanism is registered", and a probe would make what is registered
  depend on machine state.

  ⚠️ An empty registry refuses every sandbox, which at the log looks the
  same as a mechanism correctly refusing on a host that cannot confine.
  """
  @moduledoc tier: :public

  @doc """
  The mechanism module backing `target_stack`.

  Raises naming the stack when it is not registered.
  """
  @spec fetch!(atom()) :: module()
  def fetch!(target_stack) do
    case Map.fetch(mechanisms(), target_stack) do
      {:ok, module} ->
        module

      :error ->
        raise ArgumentError, """
        No mechanism is registered for the stack #{inspect(target_stack)}.

        Registered stacks: #{inspect(Map.keys(mechanisms()))}

        Add one under `config :lagrange_hosting, :sandbox_mechanisms`. There is no default
        mechanism on purpose: falling back would run tenant code under an
        isolation model nobody chose, and it would do so without any visible
        difference from a correct provision.
        """
    end
  end

  @doc "The mechanism module backing `target_stack`, or an error."
  @spec fetch(atom()) :: {:ok, module()} | {:error, {:unknown_stack, atom()}}
  def fetch(target_stack) do
    case Map.fetch(mechanisms(), target_stack) do
      {:ok, module} -> {:ok, module}
      :error -> {:error, {:unknown_stack, target_stack}}
    end
  end

  @doc "Every registered stack."
  @spec stacks() :: [atom()]
  def stacks, do: Map.keys(mechanisms())

  @doc """
  The stack a **new** environment may be created under, derived from what
  is registered, or a refusal saying why it cannot be derived.

  `target_stack` has no default, so creating an environment has to supply
  one. This answers only when the answer is forced, and refuses otherwise:

    * **exactly one registered stack** -- that one. A derivation, not a
      guess: it is the only stack this deployment can run anything under.
    * **none** -- `{:error, :no_registered_stack}`.
    * **more than one** -- `{:error, {:ambiguous_stack, stacks}}`. The
      choice between them is the operator's, and nothing here can make it.

  ⚠️ This exists instead of a hardcoded `:elixir` default. When the guess
  would be wrong, the product port's `preview/2` funnels this module's own
  `{:error, {:unknown_stack, _}}` into `{:error, :not_found}`, so a
  deployment that is not configured to run a stack looks like a missing
  row rather than a misconfiguration.
  """
  @spec derive_stack() ::
          {:ok, atom()} | {:error, :no_registered_stack} | {:error, {:ambiguous_stack, [atom()]}}
  def derive_stack do
    case Enum.sort(stacks()) do
      [stack] -> {:ok, stack}
      [] -> {:error, :no_registered_stack}
      several -> {:error, {:ambiguous_stack, several}}
    end
  end

  @doc "The whole registry, each stack's mechanism resolved by `resolve/1`."
  @spec mechanisms() :: %{atom() => module()}
  def mechanisms do
    :lagrange_hosting
    |> Lagrange.Config.get_env(:sandbox_mechanisms, %{})
    |> Map.new(fn {stack, mechanism} -> {stack, resolve(mechanism)} end)
  end

  @doc """
  The module a mechanism's name stands for (`platform/FR-133/S3`): `:beam` is
  the in-process mechanism, or the gateway client once `gateway_socket/0`
  names a socket; `:gateway` is the client; `:docker` the container
  mechanism. A module stands for itself.
  """
  @spec resolve(:beam | :gateway | :docker | module()) :: module()
  def resolve(:beam),
    do: if(gateway_socket(), do: ExSandbox.Mechanism.Gateway, else: ExSandbox.Mechanism.Beam)

  def resolve(:gateway), do: ExSandbox.Mechanism.Gateway
  def resolve(:docker), do: ExSandbox.Mechanism.Docker
  def resolve(module) when is_atom(module), do: module

  @doc "The gateway socket the client is configured to dial, or `nil`."
  @spec gateway_socket() :: String.t() | nil
  def gateway_socket, do: Lagrange.Config.get_env(:ex_sandbox, :gateway_client, [])[:socket_path]

  @doc """
  The callbacks a module must export to be a mechanism.

  Derived from the behaviour rather than listed, so the two cannot drift: a
  callback added to `ExSandbox.Mechanism` is one every registered module must
  then export, and this list finds out at the same moment the behaviour does.
  """
  @spec required_callbacks() :: [{atom(), arity()}]
  def required_callbacks do
    optional =
      ExSandbox.Mechanism.behaviour_info(:optional_callbacks)

    ExSandbox.Mechanism.behaviour_info(:callbacks) -- optional
  end
end
