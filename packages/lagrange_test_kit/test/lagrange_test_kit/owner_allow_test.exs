defmodule LagrangeTestKit.OwnerAllowTest.Reader do
  @moduledoc false
  use GenServer

  def start_link(name), do: GenServer.start_link(__MODULE__, nil, name: name)

  @impl true
  def init(nil), do: {:ok, nil}

  @impl true
  def handle_call(:greeting, _from, state), do: {:reply, KitTest.greeting(), state}

  def handle_call(:started_greeting, _from, state),
    do: {:reply, Task.async(&KitTest.greeting/0) |> Task.await(), state}

  def handle_call({:subscriber, id}, _from, state),
    do: {:reply, KitTest.Repo.get(KitTest.Subscriber, id), state}
end

defmodule LagrangeTestKit.OwnerAllowTest do
  @moduledoc "`testing/FR-1465`: a test lends itself to a process the application started."
  use KitTest.DataCase, async: true

  alias LagrangeTestKit.Owner
  alias LagrangeTestKit.OwnerAllowTest.Reader

  @reader __MODULE__.Reader

  setup_all do
    start_supervised!({Reader, @reader})
    :ok
  end

  defp borrower(name, greeting) do
    test = self()

    pid =
      spawn(fn ->
        :ok = Owner.open(self(), name)
        with_config(:lagrange_test_kit, greeting: greeting)
        send(test, {:ready, self(), KitTest.greeting()})
        serve(test)
      end)

    assert_receive {:ready, ^pid, ^greeting}
    pid
  end

  defp serve(test) do
    receive do
      {:lend, target, timeout} ->
        send(test, {:lent, self(), Owner.allow(target, self(), timeout: timeout)})
        serve(test)

      :stop ->
        :ok
    end
  end

  defp lend(borrower, target, timeout \\ 1_000) do
    send(borrower, {:lend, target, timeout})
    assert_receive {:lent, ^borrower, result}, timeout + 1_000
    result
  end

  defp stop(pid) do
    ref = Process.monitor(pid)
    send(pid, :stop)
    assert_receive {:DOWN, ^ref, :process, ^pid, _reason}
    Owner.close(pid)
  end

  @tag subject: "testing/FR-1465/S1/a-lent-process-reads-its-test-s-configuration"
  test "a lent process and what it starts read the test's values; another test reads its own" do
    with_config(:lagrange_test_kit, greeting: "bonjour")
    other = borrower("another test", "hola")

    assert Owner.allow(@reader) == :ok

    assert GenServer.call(@reader, :greeting) == "bonjour"
    assert GenServer.call(@reader, :started_greeting) == "bonjour"
    assert KitTest.greeting() == "bonjour"
    stop(other)
  end

  @tag subject: "testing/FR-1465/S2/the-process-is-released-at-the-test-s-exit"
  test "at its test's exit the process is released, alive, and reads the node's value" do
    pid = Process.whereis(@reader)
    test = borrower("a test that ends", "ciao")

    assert lend(test, pid) == :ok
    assert GenServer.call(@reader, :greeting) == "ciao"

    stop(test)

    assert Process.alive?(pid)
    assert GenServer.call(@reader, :greeting) == "hello"
  end

  @tag subject: "testing/FR-1465/S3/a-held-process-waits-then-raises"
  test "a process another live test holds raises after the timeout, naming both tests" do
    holder = borrower("the holding test", "salut")
    assert lend(holder, @reader) == :ok

    error = assert_raise ArgumentError, fn -> Owner.allow(@reader, self(), timeout: 50) end
    assert error.message =~ "the holding test"
    assert error.message =~ "#{inspect(__MODULE__)} test"

    stop(holder)
  end

  @tag subject: "LagrangeTestKit.Owner/allow-lends-once-the-holding-test-exits"
  test "a process whose holding test exits within the timeout is lent to the waiting test" do
    holder = borrower("the holding test", "salut")
    assert lend(holder, @reader) == :ok
    with_config(:lagrange_test_kit, greeting: "bonjour")

    send(holder, :stop)

    assert Owner.allow(@reader, self(), timeout: 5_000) == :ok
    assert GenServer.call(@reader, :greeting) == "bonjour"
    Owner.close(holder)
  end

  @tag subject: "testing/FR-1465/S4/a-lent-process-queries-inside-its-test-s-sandbox"
  test "a lent process reads the row its test inserted, with no sandbox allow of its own" do
    row = KitTest.Repo.insert!(%KitTest.Subscriber{email: "lent@example.com"})

    Owner.allow(@reader)

    assert GenServer.call(@reader, {:subscriber, row.id}) == row
  end
end

defmodule LagrangeTestKit.OwnerAllowNoRepoTest do
  @moduledoc "`testing/FR-1465`: a repo the test checked nothing out on is skipped."
  use KitTest.Case, async: true

  alias LagrangeTestKit.Owner
  alias LagrangeTestKit.OwnerAllowTest.Reader

  @reader __MODULE__.Reader

  setup_all do
    start_supervised!({Reader, @reader})
    :ok
  end

  @tag subject: "LagrangeTestKit.Owner/allow-skips-a-repo-with-no-connection"
  test "a test with no sandbox connection lends a process without an error" do
    with_config(:lagrange_test_kit, greeting: "hej")

    assert Owner.allow(@reader) == :ok
    assert GenServer.call(@reader, :greeting) == "hej"
  end
end
