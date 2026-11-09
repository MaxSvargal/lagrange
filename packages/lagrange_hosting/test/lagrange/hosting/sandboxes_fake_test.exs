defmodule Lagrange.Hosting.SandboxesFakeTest do
  @moduledoc """
  `Lagrange.Hosting.Sandboxes.Fake`, configured as the sandboxes double:
  releases fail as many times as a test says, then succeed, and what one
  test says is not seen by another that shares its ref.
  """
  # protects: hosting/FR-007
  use ExUnit.Case, async: true
  use LagrangeTestKit.State

  alias Lagrange.Hosting.Sandboxes
  alias Lagrange.Hosting.Sandboxes.Fake

  @moduletag config: [lagrange_hosting: [{Sandboxes, [impl: Fake]}]]

  @tag scenario: "hosting/FR-007/S1"
  @tag subject: "hosting/FR-007/S1/releases-fail-then-succeed"
  test "two failing releases, then one that succeeds and stops the sandbox" do
    assert Sandboxes.fail_next_releases("sbx-1", 2, :boom) == :ok
    assert Sandboxes.running?("sbx-1")

    assert for(_ <- 1..3, do: Sandboxes.release("sbx-1")) ==
             [{:error, :boom}, {:error, :boom}, :ok]

    refute Sandboxes.running?("sbx-1")
    assert Fake.calls("sbx-1") == [:running?, :release, :release, :release, :running?]
  end

  @tag scenario: "hosting/FR-007/S2"
  @tag subject: "hosting/FR-007/S2/another-test-does-not-see-the-failure"
  test "a failure another test set for the same ref is not seen" do
    # Another test's process: its own `$callers` chain, not this test's.
    test = self()

    other =
      spawn_link(fn ->
        :ok = Fake.fail_next_releases("sbx-1", :infinity, :boom)
        send(test, {:set, self()})

        receive do
          :release -> send(test, {:other, Fake.release("sbx-1")})
        end
      end)

    assert_receive {:set, ^other}
    assert Sandboxes.release("sbx-1") == :ok

    send(other, :release)
    assert_receive {:other, {:error, :boom}}
  end

  @tag subject: "Lagrange.Hosting.Sandboxes.Fake/infinity-never-succeeds"
  test ":infinity never succeeds, and reset clears it for this test only" do
    Fake.script("sbx-2", {:fail, :infinity, :down})

    assert for(_ <- 1..5, do: Fake.release("sbx-2")) == List.duplicate({:error, :down}, 5)
    assert Task.await(Task.async(fn -> Fake.release("sbx-2") end)) == {:error, :down}

    Fake.reset()
    assert Fake.release("sbx-2") == :ok
    assert Fake.calls("sbx-2") == [:release]
  end
end
