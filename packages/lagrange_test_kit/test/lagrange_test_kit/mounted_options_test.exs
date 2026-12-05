defmodule LagrangeTestKit.MountedOptionsTest do
  @moduledoc """
  The options of `config :lagrange_test_kit, LagrangeTestKit` the mount reads reach the
  domain suite (`testing/FR-1621`), and a key neither the mount nor `start/1` knows raises.
  """
  # protects: testing/FR-1621 - derive:, lock: and product: from config reach the mounted domain suite; an unknown key raises
  # Sync: defines the stand-in Lagrange.Examples.Domain module for the node
  use ExUnit.Case, async: false

  setup do
    [_, _] =
      Code.compile_string("""
      defmodule MountedOptionsFixture.Domain do
        use Ash.Domain, validate_config_inclusion?: false
      end

      defmodule Lagrange.Examples.Domain do
        defmacro __using__(opts) do
          :persistent_term.put({__MODULE__, :options}, opts)
          nil
        end
      end
      """)

    on_exit(fn ->
      :code.purge(Lagrange.Examples.Domain)
      :code.delete(Lagrange.Examples.Domain)
      :code.purge(MountedOptionsFixture.Domain)
      :code.delete(MountedOptionsFixture.Domain)
      :persistent_term.erase({Lagrange.Examples.Domain, :options})
    end)

    :ok
  end

  @tag subject: "testing/FR-1621/the-config-options-reach-the-domain-suite"
  test "derive:, lock: and product: of the config reach the domain suite" do
    options =
      LagrangeTestKit.mount_options(
        derive: [:constraints],
        lock: "derived.lock",
        product: Kernel,
        domains: [MountedOptionsFixture.Domain],
        files: [],
        migrations: [],
        reason: "text"
      )

    assert [LagrangeTestKit.Mounted.Lagrange.Examples.Domain.MountedOptionsFixture.Domain] =
             LagrangeTestKit.Mounted.mount!(options)

    sent = :persistent_term.get({Lagrange.Examples.Domain, :options})
    assert sent[:derive] == [:constraints]
    assert sent[:lock] == "derived.lock"
    assert sent[:product] == Kernel
  end

  @tag subject: "LagrangeTestKit.Mounted.mount!/1/the-defaults-derive-all-and-hold-a-lock"
  test "with no derive: or lock: the domain suite derives all five kinds and holds test/derived.lock" do
    options =
      LagrangeTestKit.mount_options(domains: [MountedOptionsFixture.Domain], files: [])

    assert [_suite] = LagrangeTestKit.Mounted.mount!(options)

    sent = :persistent_term.get({Lagrange.Examples.Domain, :options})

    assert sent[:derive] == [
             :constraints,
             :identities,
             :read_back,
             :references,
             :without_argument
           ]

    assert sent[:lock] == "test/derived.lock"
  end

  @tag subject: "testing/FR-1621/an-unknown-option-raises"
  test "an option neither the mount nor start/1 knows raises" do
    error =
      assert_raise ArgumentError, fn ->
        LagrangeTestKit.mount_options(derive: [], lok: "derived.lock", tiers: [])
      end

    assert error.message =~ ":lok"
    assert error.message =~ ":lock"
  end
end
