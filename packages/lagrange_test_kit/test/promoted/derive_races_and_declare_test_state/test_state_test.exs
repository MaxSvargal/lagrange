defmodule Lagrange.Promoted.DeriveRacesAndDeclareTestState.TestStateLeftTest do
  @moduledoc "The first of two async modules tagging the same key."
  use KitTest.Case, async: true

  @moduletag config: [lagrange_test_kit: [greeting: :left]]

  @tag scenario: "testing/FR-039/S1"
  test "the left module reads its own value from a process it started" do
    assert Task.await(Task.async(&KitTest.greeting/0)) == :left
    assert Application.get_env(:lagrange_test_kit, :greeting) == "hello"
  end
end

defmodule Lagrange.Promoted.DeriveRacesAndDeclareTestState.TestStateRightTest do
  @moduledoc "The second of two async modules tagging the same key."
  use KitTest.Case, async: true

  @moduletag config: [lagrange_test_kit: [greeting: :right]]

  @tag subject: "LagrangeTestKit.State/right-module-reads-its-own-value"
  test "the right module reads its own value from a process it started" do
    assert Task.await(Task.async(&KitTest.greeting/0)) == :right
    assert Application.get_env(:lagrange_test_kit, :greeting) == "hello"
  end
end

defmodule Lagrange.Promoted.DeriveRacesAndDeclareTestState.TestStateTagsTest do
  @moduledoc """
  `testing/FR-039`: a tagged temp dir is gone after its test, and a tagged
  telemetry handler delivers to its test and is detached at exit.
  """
  use KitTest.Case, async: true

  defp as_a_test(tags, body) do
    parent = self()

    {pid, ref} =
      spawn_monitor(fn ->
        context =
          LagrangeTestKit.State.setup(Map.merge(%{module: __MODULE__, test: :child}, tags))

        body.(Map.new(context))
        send(parent, {:context, self(), Map.new(context)})

        receive do
          :finish -> :ok
        end
      end)

    assert_receive {:context, ^pid, context}
    {pid, ref, context}
  end

  defp finish({pid, ref, context}) do
    watcher = Map.fetch!(context, :state_watcher)
    watch = Process.monitor(watcher)
    send(pid, :finish)
    assert_receive {:DOWN, ^ref, :process, ^pid, _}
    assert_receive {:DOWN, ^watch, :process, ^watcher, _}, 1_000
  end

  describe "a tagged temp dir" do
    @describetag scenario: "testing/FR-039/S2"

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "a directory a tagged test wrote to no longer exists after it ends", %{tmp_dir: dir} do
      child =
        as_a_test(%{tmp_dir: dir}, fn context ->
          File.write!(Path.join(context.tmp_dir, "written.txt"), "x")
        end)

      assert File.exists?(Path.join(dir, "written.txt"))
      finish(child)
      refute File.exists?(dir)
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    test "a case template's :tmp_dir test is watched" do
      assert %{state_watcher: watcher} = LagrangeTestKit.State.context()
      assert Process.alive?(watcher)
    end
  end

  describe "a tagged telemetry handler" do
    @describetag scenario: "testing/FR-039/S3"

    @tag telemetry: [[:contract_state, :scoped]]
    test "an event a started process emits reaches the test" do
      Task.await(
        Task.async(fn -> :telemetry.execute([:contract_state, :scoped], %{n: 1}, %{}) end)
      )

      assert_receive {:telemetry, [:contract_state, :scoped], %{n: 1}, %{}}
    end

    test "no handler for the event remains after the test ends" do
      event = [:contract_state, :"ended_#{System.unique_integer([:positive])}"]
      parent = self()

      child =
        as_a_test(%{telemetry: [event]}, fn _context ->
          Task.await(Task.async(fn -> :telemetry.execute(event, %{n: 2}, %{}) end))

          receive do
            {:telemetry, ^event, %{n: 2}, _} -> send(parent, :child_received)
          after
            1_000 -> send(parent, :child_missed)
          end
        end)

      assert_receive :child_received
      assert :telemetry.list_handlers(event) != []
      finish(child)
      assert :telemetry.list_handlers(event) == []
    end
  end
end
