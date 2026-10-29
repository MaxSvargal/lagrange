defmodule Lagrange.Hosting.MechanismRegistryTest do
  @moduledoc """
  Every registered mechanism is complete *at build time*
  (contracts/mechanism.md §Registration).

  A mechanism is resolved from configuration, so the compiler never connects
  `config :lagrange_hosting, :sandbox_mechanisms` to `ExSandbox.Mechanism`. A module
  missing `destroy/1` compiles, boots and provisions cleanly, and fails the
  first time somebody destroys a sandbox, with a live sandbox already running.
  So the test runs over configuration, not a hard-coded list: new stacks
  arrive without orchestration changing.

  `required_callbacks/0` subtracts the behaviour's optional callbacks from its
  full callback list, so the contract has one copy. The two assertions below
  pin the *derivation* (every required callback present, the optional one
  excluded) without the per-module checks depending on a literal list.

  ⚠️ The literal below is a TRIPWIRE, not the contract: it alone says the seam
  changed shape. Update it deliberately when it fires; do not derive it.
  """
  use ExUnit.Case, async: true
  # guards: sandbox requirement: registration stays explicit, with no default mechanism

  alias Lagrange.Hosting.Registry

  @required ~w(provision start stop destroy status list_running usage execute)a

  describe "the required-callback list is derived from the behaviour" do
    @tag subject: "Lagrange.Hosting.Registry/every-mechanism-callback-required"
    test "every mechanism callback is required" do
      names = Registry.required_callbacks() |> Enum.map(&elem(&1, 0)) |> Enum.sort()

      assert Enum.sort(@required) == names,
             """
             The callbacks listed here are the mechanism seam.
             Derived from the behaviour: #{inspect(names)}

             If a callback was added to `ExSandbox.Mechanism` on purpose, this
             list changes here *and* every registered mechanism must grow it --
             which is what the per-module test below then enforces.
             """
    end

    @tag subject: "Lagrange.Hosting.Registry/capability-callbacks-optional-therefore-required"
    test "the capability callbacks are optional and therefore not required" do
      # Both are optional because a mechanism that needs nothing from the host,
      # or builds nothing itself, is legitimate; requiring either would force an
      # empty stub whose only effect is to make the seam look larger than it is.
      #
      # ⚠️ `ExSandbox.ensure_capable/2` defaults both to the stricter gate (no
      # requirements means needs everything; nothing constructed means builds
      # nothing), so omitting a callback never weakens the check.
      refute {:required_capabilities, 0} in Registry.required_callbacks()
      refute {:constructed_capabilities, 0} in Registry.required_callbacks()
    end
  end

  describe "every configured mechanism is complete" do
    @tag subject: "Lagrange.Hosting.Registry/each-registered-module-loadable"
    test "each registered module is loadable" do
      unloadable =
        for {stack, module} <- Registry.mechanisms(),
            not Code.ensure_loaded?(module),
            do: {stack, module}

      assert unloadable == [],
             "these registered mechanisms do not exist: #{inspect(unloadable)}"
    end

    @tag subject:
           "Lagrange.Hosting.Registry/each-registered-module-exports-every-required-callback"
    test "each registered module exports every required callback" do
      missing =
        for {stack, module} <- Registry.mechanisms(),
            Code.ensure_loaded?(module),
            absent =
              Enum.reject(Registry.required_callbacks(), fn {fun, arity} ->
                function_exported?(module, fun, arity)
              end),
            absent != [],
            do: {stack, module, absent}

      assert missing == [],
             """
             Incomplete mechanisms:

             #{Enum.map_join(missing, "\n", fn {stack, module, absent} -> "  #{inspect(stack)} -> #{inspect(module)} is missing #{inspect(absent)}" end)}

             A mechanism missing a callback fails at the first call to it, not at
             the build -- and for `destroy/1` that means failing while a live
             sandbox is already running (contracts/mechanism.md §Registration).
             """
    end

    @tag subject: "Lagrange.Hosting.Registry/each-registered-module-declares-behaviour"
    test "each registered module declares the behaviour" do
      # Exporting the right functions by coincidence is not the same as
      # implementing the seam: the `@behaviour` attribute is what makes the
      # compiler warn when a callback's signature drifts.
      undeclared =
        for {stack, module} <- Registry.mechanisms(),
            Code.ensure_loaded?(module),
            behaviours =
              module.module_info(:attributes) |> Keyword.get_values(:behaviour) |> List.flatten(),
            ExSandbox.Mechanism not in behaviours,
            do: {stack, module}

      assert undeclared == [],
             "these mechanisms do not declare `@behaviour ExSandbox.Mechanism`: #{inspect(undeclared)}"
    end
  end

  describe "an incomplete mechanism" do
    @tag subject: "Lagrange.Hosting.Registry/caught-per-module-check-rather-than-first"
    test "is caught by the per-module check rather than at first use" do
      # ⚠️ The per-module tests pass vacuously when nothing is registered, the
      # default unless `AXONN_SANDBOX_MECHANISMS` names something; this gives
      # the check an incomplete mechanism to fail against.
      defmodule HalfAMechanism do
        @moduledoc false
        def provision(sandbox), do: {:ok, sandbox}
        def start(sandbox), do: {:ok, sandbox}
      end

      previous = Lagrange.Config.get_env(:lagrange_hosting, :sandbox_mechanisms, %{})

      LagrangeTestKit.Config.with_config(:lagrange_hosting,
        sandbox_mechanisms: Map.put(previous, :half, HalfAMechanism)
      )

      absent =
        Enum.reject(Registry.required_callbacks(), fn {fun, arity} ->
          function_exported?(HalfAMechanism, fun, arity)
        end)

      assert {:destroy, 1} in absent,
             "a mechanism with no `destroy/1` must be reported incomplete: #{inspect(absent)}"

      refute {:provision, 1} in absent,
             "the check reports callbacks that ARE exported as missing"
    end
  end

  describe "resolution" do
    @tag subject: "Lagrange.Hosting.Registry/unknown-stack-raises-names-stack"
    test "an unknown stack raises and names the stack" do
      error = assert_raise ArgumentError, fn -> Registry.fetch!(:nonexistent_stack) end
      assert error.message =~ ":nonexistent_stack"
    end

    @tag subject: "Lagrange.Hosting.Registry/unknown-stack-never-resolves-default"
    test "an unknown stack never resolves to a default" do
      # The failure mode this guards is silent, not loud: a fallback mechanism
      # produces a *working* sandbox under an isolation model nobody selected,
      # and a working sandbox looks the same whichever mechanism made it.
      assert Registry.fetch(:nonexistent_stack) == {:error, {:unknown_stack, :nonexistent_stack}}
    end

    @tag subject: "Lagrange.Hosting.Registry/registered-stack-resolves-module"
    test "a registered stack resolves to its module" do
      defmodule StubMechanism do
        @moduledoc false
      end

      previous = Lagrange.Config.get_env(:lagrange_hosting, :sandbox_mechanisms, %{})

      LagrangeTestKit.Config.with_config(:lagrange_hosting,
        sandbox_mechanisms: Map.put(previous, :stub, StubMechanism)
      )

      assert Registry.fetch!(:stub) == StubMechanism
      assert Registry.fetch(:stub) == {:ok, StubMechanism}
      assert :stub in Registry.stacks()
    end
  end
end
