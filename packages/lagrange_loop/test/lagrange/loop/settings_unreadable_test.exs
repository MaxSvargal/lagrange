defmodule Lagrange.Loop.SettingsUnreadableTest do
  # protects: coding-loop/FR-10243 the watch opens one orchestrator item the
  # first tick it reads loop settings it cannot load, naming the commit and
  # the refusal, and closes it once a readable tree reaches main.
  # protects: gates/FR-2001 the running Config refuses a reviewer on the
  # coder's model in a `.gatehouse.exs`.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Git, Inbox}

  @same ~s([models: [coder: "opus", reviewer: "opus", fallback: "sonnet"]])
  @refusal "[models: [reviewer:]] and [models: [coder:]] both run on opus"

  defp items(root),
    do:
      root
      |> Inbox.items()
      |> Enum.filter(&String.starts_with?(&1.key || "", "settings-unreadable:"))

  @tag scenario: "coding-loop/FR-10243/S1"
  test "unreadable settings open one item naming the commit until a readable tree lands", %{
    dir: dir
  } do
    root = repo!(dir, %{"c" => planned()}, config: @same)
    commit = Git.commit(root, "HEAD")

    for _ <- 1..2 do
      assert %{start: [], waiting: [{".gatehouse.exs", _}]} = tick(root)
    end

    assert [item] = items(root)
    assert item.key == "settings-unreadable:" <> Lagrange.Loop.Steward.Repository.name(root)
    assert item.addressee == "orchestrator"
    assert item.reason =~ commit
    assert item.reason =~ @refusal

    file = Path.join(root, ".gatehouse.exs")
    File.write!(file, String.replace(File.read!(file), ~s(reviewer: "opus", ), ""))
    git!(root, ["commit", "-q", "-am", "readable settings"])
    tick(root)

    assert items(root) == []
  end

  @tag scenario: "gates/FR-2001/S2"
  test "the settings check refuses a reviewer on the coder's model with Config's message", %{
    dir: dir
  } do
    root = repo!(dir, %{}, config: @same)

    assert {:error, message} = Gatehouse.Config.check(root)
    assert message =~ ".gatehouse.exs: loop: " <> @refusal

    file = Path.join(root, ".gatehouse.exs")
    File.write!(file, String.replace(File.read!(file), ~s(reviewer: "opus", ), ""))
    assert Gatehouse.Config.check(root) == :ok
  end
end
