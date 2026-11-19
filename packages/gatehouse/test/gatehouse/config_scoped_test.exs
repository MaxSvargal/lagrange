defmodule Gatehouse.ConfigScopedTest do
  @moduledoc "`testing/FR-1333` S1 to S4: a gatehouse seam scoped to the test that sets it."
  # protects: an async test's root or port seam never reaches a neighbour, and a neighbour's never reaches it
  use ExUnit.Case, async: true

  alias Gatehouse.Config

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # A seam no other module reads, so the node-wide writes of S2 and S4 reach
  # no neighbour.
  @probe :config_scoped_test_probe

  setup do
    on_exit(fn -> Config.delete_override(@probe) end)
  end

  # A stand-in for a test process: it scopes `key`, tells the test it did,
  # waits until the test lets it read, and reads `read` from a Task.
  defp scoping(key, value, read) do
    test = self()

    spawn_link(fn ->
      Config.put_scoped(key, value)
      send(test, {:scoped, self()})

      receive do
        :read -> send(test, {:read, self(), Task.await(Task.async(read))})
      end
    end)
  end

  defp reading(pid) do
    send(pid, :read)
    assert_receive {:read, ^pid, value}
    value
  end

  defp elsewhere(fun) do
    test = self()
    spawn(fn -> send(test, {:elsewhere, fun.()}) end)
    assert_receive {:elsewhere, value}
    value
  end

  @tag scenario: "testing/FR-1333/S1"
  test "two async tests read their own root", %{tmp_dir: dir} do
    node_wide = Application.get_env(:gatehouse, :overrides, [])
    a = Path.join(dir, "a")
    b = Path.join(dir, "b")

    first = scoping(:root, a, &Config.root/0)
    second = scoping(:root, b, &Config.root/0)
    assert_receive {:scoped, ^first}
    assert_receive {:scoped, ^second}

    assert reading(first) == a
    assert reading(second) == b
    assert Application.get_env(:gatehouse, :overrides, []) == node_wide
  end

  @tag scenario: "testing/FR-1333/S2"
  test "a process outside the chain reads the node value until it is lent the scope" do
    Config.put_override(@probe, 42_001)
    Config.put_scoped(@probe, 41_001)
    test = self()

    outside =
      spawn(fn ->
        send(test, {:before, Config.override(@probe)})

        receive do
          :again -> send(test, {:after, Config.override(@probe)})
        end
      end)

    assert_receive {:before, 42_001}
    :ok = Config.lend(outside)
    send(outside, :again)
    assert_receive {:after, 41_001}
  end

  @tag scenario: "testing/FR-1333/S3"
  test "a scope ends with its test" do
    Config.put_override(@probe, :node)
    test = self()

    owner =
      spawn(fn ->
        me = self()
        Config.put_scoped(@probe, :scoped)
        borrower = spawn(fn -> reader(test, :lent) end)
        :ok = Config.lend(borrower)

        # The chain a Task the owner started would carry.
        carrier =
          spawn(fn ->
            Process.put(:"$callers", [me])
            reader(test, :carried)
          end)

        send(test, {:started, borrower, carrier})
        receive(do: (:exit -> :ok))
      end)

    assert_receive {:started, borrower, carrier}
    assert read(borrower, :lent) == :scoped
    assert read(carrier, :carried) == :scoped

    ref = Process.monitor(owner)
    send(owner, :exit)
    assert_receive {:DOWN, ^ref, :process, ^owner, _}

    assert read(borrower, :lent) == :node
    assert read(carrier, :carried) == :node
    assert until_empty(fn -> Config.lent_rows(owner) end) == []
  end

  defp reader(test, tag) do
    receive do
      :read ->
        send(test, {tag, Config.override(@probe)})
        reader(test, tag)
    end
  end

  defp read(pid, tag) do
    send(pid, :read)
    assert_receive {^tag, value}
    value
  end

  # The holder drops an ended owner's rows on its own monitor message, which
  # may reach it just after the test's.
  defp until_empty(fun, tries \\ 100) do
    case fun.() do
      [] ->
        []

      rows when tries == 0 ->
        rows

      _rows ->
        :erlang.yield()
        until_empty(fun, tries - 1)
    end
  end

  @tag scenario: "testing/FR-1333/S4"
  test "a scoped value wins over the node-wide one", %{tmp_dir: dir} do
    Config.put_override(@probe, Path.join(dir, "node"))
    Config.put_scoped(@probe, Path.join(dir, "scoped"))

    assert Config.override(@probe) == Path.join(dir, "scoped")
    assert Task.await(Task.async(fn -> Config.override(@probe) end)) == Path.join(dir, "scoped")
    assert elsewhere(fn -> Config.override(@probe) end) == Path.join(dir, "node")
  end
end
