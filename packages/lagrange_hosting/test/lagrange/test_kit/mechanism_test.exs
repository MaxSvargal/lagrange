defmodule Lagrange.Hosting.Test.MechanismTest do
  @moduledoc "`testing/FR-311`: the fake sandbox mechanism."
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Hosting.Test.{Generators, Mechanism}

  defp sandbox(id),
    do: %ExSandbox.Sandbox{id: id, owner_ref: "owner", template_ref: "elixir", context: %{}}

  @tag scenario: "testing/FR-1030/S2"
  test "a sandbox built through the kit provisions, starts and reports running" do
    Mechanism.install()
    box = Mechanism.sandbox(memory_limit_mb: 512, context: %{slot: "a"})

    assert %ExSandbox.Sandbox{memory_limit_mb: 512, owner_ref: "owner", template_ref: "elixir"} =
             box

    assert {:ok, provisioned} = Mechanism.provision(box)
    assert {:ok, %{context: %{slot: "a", address: _}}} = Mechanism.start(provisioned)
    assert {:ok, :running} = Mechanism.status(box)
    assert Mechanism.sandbox().id != Mechanism.sandbox().id
  end

  @tag scenario: "testing/FR-311/S1"
  test "a healthy double moves the status and records each call in order" do
    stack = Mechanism.install()
    assert {:ok, ^stack} = Lagrange.Hosting.Registry.derive_stack()
    assert {:ok, Mechanism} = Lagrange.Hosting.Registry.fetch(stack)

    box = sandbox("a")
    assert {:ok, %{mechanism_ref: "fake-a"}} = Mechanism.provision(box)
    assert {:ok, :provisioned} = Mechanism.status(box)
    assert {:ok, %{context: %{address: address}}} = Mechanism.start(box)
    assert {:ok, ^address} = Mechanism.address(box)
    assert {:ok, ["fake-a"]} = Mechanism.list_running()
    assert :ok = Mechanism.destroy(box)
    assert {:ok, :absent} = Mechanism.status(box)

    assert Mechanism.calls("a") == [:provision, :status, :start, :destroy, :status]
    assert {:list_running, nil} in Mechanism.calls()
    assert %{id: "a"} = Mechanism.last(:start)
    assert Mechanism.last(:usage) == nil
  end

  @tag scenario: "testing/FR-311/S2"
  test "a failing double errors every call until healed" do
    Mechanism.install(:failing)
    box = sandbox("b")

    assert {:error, :mechanism_error} = Mechanism.provision(box)
    assert {:error, :mechanism_error} = Mechanism.status(box)
    Mechanism.heal()
    assert {:ok, _} = Mechanism.provision(box)
  end

  @tag scenario: "testing/FR-311/S2"
  test "a healing double fails each callback once per sandbox" do
    Mechanism.install(:healing)

    assert {:error, :mechanism_error} = Mechanism.start(sandbox("c"))
    assert {:ok, _} = Mechanism.start(sandbox("c"))
    assert {:error, :mechanism_error} = Mechanism.start(sandbox("d"))
  end

  @tag scenario: "testing/FR-311/S2"
  test "fail_next fails one call of one callback" do
    Mechanism.install()
    Mechanism.fail_next(:stop, :timeout)

    assert {:error, :timeout} = Mechanism.stop(sandbox("e"))
    assert {:ok, _} = Mechanism.stop(sandbox("e"))
  end

  @tag scenario: "testing/FR-311/S3"
  test "the double belongs to the test that installed it" do
    Mechanism.install(:healthy, stack: :fake)
    Mechanism.set_status("f", :running)

    assert {true, {:ok, :running}} =
             Task.async(fn -> {Mechanism.installed?(), Mechanism.status_of("f")} end)
             |> Task.await()

    parent = self()
    {pid, ref} = spawn_monitor(fn -> send(parent, {:outsider, Mechanism.installed?()}) end)
    assert_receive {:outsider, false}
    assert_receive {:DOWN, ^ref, :process, ^pid, _}
  end

  @tag scenario: "testing/FR-311/S4"
  @tag given: [:sandbox]
  test "given: [:sandbox] installs a healthy double under the derived stack" do
    assert Mechanism.installed?()
    assert {:ok, :elixir} = Lagrange.Hosting.Registry.derive_stack()
  end

  @tag scenario: "testing/FR-311/S4"
  test "an environment built with no stack registered takes the double's" do
    assert {:error, :no_registered_stack} = Lagrange.Hosting.Registry.derive_stack()
    assert %{target_stack: :elixir} = Generators.environment()
    assert Mechanism.installed?()
  end
end
