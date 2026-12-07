defmodule VisitorSignIn.StoreTest do
  # protects: both stores spend an entry once and tell a replay, an expiry and an unknown key apart
  use ExUnit.Case, async: true

  alias VisitorSignIn.Store

  defp checks(store) do
    Store.put(store, :t, "k", %{email: "a@example.com"}, "acct-1", 100)
    assert {:ok, %{email: "a@example.com"}} = Store.peek(store, :t, "k", 50)
    assert {:ok, %{email: "a@example.com"}} = Store.spend(store, :t, "k", 50)
    assert {:error, :replayed} = Store.spend(store, :t, "k", 50)
    assert {:error, :invalid} = Store.spend(store, :t, "other", 50)

    Store.put(store, :t, "late", 1, nil, 100)
    assert {:error, :expired} = Store.spend(store, :t, "late", 100)
    Store.touch(store, :t, "late", 200)
    assert {:ok, 1} = Store.peek(store, :t, "late", 150)

    assert :ok = Store.claim(store, :c, "n", 100)
    assert {:error, :replayed} = Store.claim(store, :c, "n", 100)

    assert [1, 2, 1] = [
             Store.hit(store, :h, "a", 10, 60),
             Store.hit(store, :h, "a", 20, 60),
             Store.hit(store, :h, "a", 80, 60)
           ]

    Store.put(store, :s, "s1", 1, "acct-1", 1000)
    Store.put(store, :s, "s2", 2, "acct-1", 1000)
    Store.drop_subject(store, :s, "acct-1")
    assert {:error, :replayed} = Store.peek(store, :s, "s1", 10)
    assert {:error, :replayed} = Store.peek(store, :s, "s2", 10)
  end

  test "the memory store" do
    {:ok, pid} = Store.Memory.start_link()
    checks({Store.Memory, pid})
  end

  @tag :database
  test "the Ecto store" do
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(VisitorSignIn.Test.Repo)
    checks({Store.Ecto, VisitorSignIn.Test.Repo})
  end
end
