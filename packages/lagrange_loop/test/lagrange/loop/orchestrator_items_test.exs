defmodule Lagrange.Loop.OrchestratorItemsTest do
  # protects: coding-loop/FR-1618 the inbox wait and its durable cursor.
  use Lagrange.Loop.Case, async: false, reason: "changes the process working directory"

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.{InboxCursor, Item}

  defp open!(root, addressee, reason),
    do:
      Ash.create!(
        Item,
        %{repo_root: root, kind: "question", addressee: addressee, reason: reason},
        action: :open
      )

  defp wait(root, seconds, opts \\ []),
    do:
      Inbox.wait_from(
        root,
        "orchestrator",
        seconds,
        Keyword.merge([client: "dev2", poll_ms: 20], opts)
      )

  defp cursor(root) do
    InboxCursor |> Ash.read!() |> Enum.find(&(&1.repo_root == root and &1.client == "dev2"))
  end

  describe "coding-loop/FR-1618" do
    @describetag :fr1618

    @tag scenario: "coding-loop/FR-1618/S1"
    test "a wait returns at the first new item of its addressee", %{dir: dir} do
      root = repo!(dir, %{})
      open!(root, "orchestrator", "old")
      assert [%{reason: "old"}] = wait(root, 1, from_start: true)

      waiter = Task.async(fn -> wait(root, 30) end)
      open!(root, "person", "someone else's")
      assert Task.yield(waiter, 200) == nil
      new = open!(root, "orchestrator", "new")

      assert [%{id: id}] = Task.await(waiter, 5000)
      assert id == new.id
      assert Map.has_key?(cursor(root).seen, new.id)
    end

    @tag scenario: "coding-loop/FR-1618/S2"
    test "a new session reads from the old cursor", %{dir: dir} do
      root = repo!(dir, %{})
      open!(root, "orchestrator", "A")
      open!(root, "orchestrator", "B")
      assert [_, _] = wait(root, 1, from_start: true)
      open!(root, "orchestrator", "C")

      assert [%{reason: "C"}] = Task.await(Task.async(fn -> wait(root, 1) end))
      assert wait(root, 0) == []
    end

    @tag scenario: "coding-loop/FR-1618/S2"
    test "an item that changed after the cursor prints again", %{dir: dir} do
      root = repo!(dir, %{})
      item = open!(root, "orchestrator", "first")
      assert [_] = wait(root, 1, from_start: true)
      Ash.update!(item, %{reason: "second"}, action: :revise)
      assert [%{reason: "second"}] = wait(root, 1)
    end

    @tag scenario: "coding-loop/FR-1618/S3"
    test "a wait that times out prints nothing and keeps the cursor", %{dir: dir} do
      root = repo!(dir, %{})
      open!(root, "orchestrator", "A")
      assert [_] = wait(root, 1, from_start: true)
      before = cursor(root)

      {micros, []} = :timer.tc(fn -> wait(root, 1) end)
      assert micros >= 900_000
      assert cursor(root).seen == before.seen
      assert cursor(root).seen_at == before.seen_at
    end

    test "a first wait with no cursor reads from the items open now", %{dir: dir} do
      root = repo!(dir, %{})
      open!(root, "orchestrator", "before")
      assert wait(root, 0) == []
      open!(root, "orchestrator", "after")
      assert [%{reason: "after"}] = wait(root, 1)
    end

    test "the command takes --for, --client and --from-start", %{dir: dir} do
      root = repo!(dir, %{})
      open!(root, "orchestrator", "waiting item")

      out =
        ExUnit.CaptureIO.capture_io(fn ->
          File.cd!(root, fn ->
            Mix.Tasks.Lagrange.Loop.command(
              ~w(inbox --for orchestrator --wait 1 --client dev2 --from-start),
              []
            )
          end)
        end)

      assert out =~ "waiting item"
    end
  end
end
