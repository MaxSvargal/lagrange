defmodule Gatehouse.HeavyRunTest do
  # Sync: it sets the port and state directory in the node's environment.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Gatehouse.HeavyRun
  alias Gatehouse.Tests.Lanes

  @moduletag :tmp_dir
  @moduletag timeout: 120_000

  @wait_for_file ~S"""
  wait = fn path -> Stream.repeatedly(fn -> Process.sleep(50); File.exists?(path) end) |> Enum.find(& &1) end
  """

  setup %{tmp_dir: dir} do
    previous =
      for name <- ["GATEHOUSE_HEAVY_PORT", "XDG_STATE_HOME"], do: {name, System.get_env(name)}

    System.put_env("GATEHOUSE_HEAVY_PORT", Integer.to_string(free_port()))
    System.put_env("XDG_STATE_HOME", dir)

    on_exit(fn ->
      System.delete_env("GATEHOUSE_HEAVY_RUN")
      Enum.each(previous, fn {name, value} -> restore(name, value) end)
    end)

    :ok
  end

  defp restore(name, nil), do: System.delete_env(name)
  defp restore(name, value), do: System.put_env(name, value)

  defp free_port do
    {:ok, socket} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
    {:ok, port} = :inet.port(socket)
    :gen_tcp.close(socket)

    case :gen_tcp.listen(port + 1, ip: {127, 0, 0, 1}) do
      {:ok, next} ->
        :gen_tcp.close(next)
        port

      {:error, _} ->
        free_port()
    end
  end

  defp port_number, do: String.to_integer(System.fetch_env!("GATEHOUSE_HEAVY_PORT"))

  # A real OS process: a BEAM with this module on its path running `script`,
  # each line it prints a `{port, {:data, {:eol, line}}}` to the test.
  defp beam(script, opts \\ []) do
    path = Application.app_dir(:gatehouse, "ebin")

    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:line, 4096},
        {:args, ["-pa", path, "-e", @wait_for_file <> script]},
        {:cd, Keyword.get(opts, :cd, File.cwd!())}
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-9", to_string(pid)], stderr_to_stdout: true) end)
    %{port: port, pid: pid}
  end

  # A holder that stays in the lock until `release` exists.
  defp holder(label, release) do
    beam(~s"""
    Gatehouse.HeavyRun.hold(#{inspect(label)}, fn ->
      IO.puts("in")
      wait.(#{inspect(release)})
    end)
    """)
  end

  defp heard(%{port: port}, text, timeout \\ 30_000) do
    receive do
      {^port, {:data, {:eol, line}}} ->
        if line =~ text, do: line, else: heard(%{port: port}, text, timeout)

      {^port, {:exit_status, status}} ->
        flunk("process exited #{status} before saying #{text}")
    after
      timeout -> flunk("nothing said #{text}")
    end
  end

  defp silent(%{port: port}, text, for_ms) do
    deadline = System.monotonic_time(:millisecond) + for_ms
    silent(port, text, deadline, :loop)
  end

  defp silent(port, text, deadline, :loop) do
    remaining = deadline - System.monotonic_time(:millisecond)

    if remaining > 0 do
      receive do
        {^port, {:data, {:eol, line}}} ->
          refute line =~ text
          silent(port, text, deadline, :loop)
      after
        remaining -> :ok
      end
    else
      :ok
    end
  end

  defp alive?(pid), do: match?({_, 0}, System.cmd("ps", ["-p", to_string(pid)]))

  describe "testing/FR-935/S1" do
    @tag subject: "testing/FR-935/S1"
    test "testing/FR-935/S1 a second process waits until the first is out", %{tmp_dir: dir} do
      release = Path.join(dir, "release")
      first = holder("first", release)
      heard(first, "in")

      second = holder("second", release <> "-second")
      silent(second, ~r/^in$/, 2_500)

      File.write!(release, "")
      heard(second, ~r/^in$/)
      File.write!(release <> "-second", "")
    end

    @tag subject: "testing/FR-935/S1"
    test "testing/FR-935/S1 a caller that raises frees the lock and its record", %{tmp_dir: dir} do
      assert_raise RuntimeError, fn -> HeavyRun.hold("x", fn -> raise "boom" end) end
      assert_raise RuntimeError, fn -> HeavyRun.turn("x", fn -> raise "boom" end) end

      assert HeavyRun.hold("x", fn -> :in end) == :in
      assert System.get_env("GATEHOUSE_HEAVY_RUN") == nil
      assert Path.wildcard(Path.join(dir, "gatehouse/*")) == []
    end
  end

  describe "testing/FR-935/S2" do
    @tag subject: "testing/FR-935/S2"
    test "testing/FR-935/S2 a waiter prints its holder's label, pid and directory", %{
      tmp_dir: dir
    } do
      release = Path.join(dir, "release")
      first = holder("mix prepush", release)
      heard(first, "in")

      waiter = holder("mix test.lanes --full", release <> "-waiter")

      line = heard(waiter, "is waiting for")
      assert line =~ "mix test.lanes --full is waiting for mix prepush"
      assert line =~ "pid #{first.pid}"
      assert line =~ File.cwd!()

      File.write!(release, "")
      File.write!(release <> "-waiter", "")
      heard(waiter, ~r/^in$/)
    end

    @tag subject: "testing/FR-935/S2"
    test "testing/FR-935/S2 a holder with no record, as an old sleeper, is named by port", %{
      tmp_dir: dir
    } do
      {:ok, socket} = :gen_tcp.listen(port_number(), ip: {127, 0, 0, 1})
      waiter = holder("second", Path.join(dir, "release"))

      assert heard(waiter, "is waiting for") =~ "lsof -nP -iTCP:#{port_number()}"

      :gen_tcp.close(socket)
      heard(waiter, ~r/^in$/)
      File.write!(Path.join(dir, "release"), "")
    end
  end

  describe "testing/FR-935/S3" do
    @tag subject: "testing/FR-935/S3"
    test "testing/FR-935/S3 SIGKILL of the holder frees the lock while its command lives on", %{
      tmp_dir: dir
    } do
      child_pid = Path.join(dir, "child.pid")

      fake_heavy = "echo $$ > #{child_pid}; exec sleep 60"

      killed =
        beam(~s"""
        Gatehouse.HeavyRun.hold("fake heavy", fn ->
          IO.puts("in")
          System.cmd("/bin/sh", ["-c", #{inspect(fake_heavy)}])
        end)
        """)

      heard(killed, "in")
      child = wait_for_pid(child_pid)
      on_exit(fn -> System.cmd("kill", ["-9", child], stderr_to_stdout: true) end)

      waiter = holder("waiter", Path.join(dir, "release"))
      heard(waiter, "is waiting for")

      {_, 0} = System.cmd("kill", ["-9", to_string(killed.pid)])

      began = System.monotonic_time(:millisecond)
      heard(waiter, ~r/^in$/)
      assert System.monotonic_time(:millisecond) - began < 5_000

      assert alive?(child), "the fake heavy command was left running"
      File.write!(Path.join(dir, "release"), "")
    end
  end

  defp wait_for_pid(path) do
    case File.read(path) do
      {:ok, text} when text != "" ->
        String.trim(text)

      _ ->
        Process.sleep(50)
        wait_for_pid(path)
    end
  end

  describe "testing/FR-935/S4" do
    @tag subject: "testing/FR-935/S4"
    test "testing/FR-935/S4 a child's hold runs at once, and its turns run one after another", %{
      tmp_dir: dir
    } do
      inside = Path.join(dir, "inside")
      path = Application.app_dir(:gatehouse, "ebin")

      child = fn script ->
        ~s|System.cmd("elixir", ["-pa", #{inspect(path)}, "-e", #{inspect(script)}], into: IO.stream(:stdio, :line), stderr_to_stdout: true)|
      end

      nested_hold = ~s|Gatehouse.HeavyRun.hold("nested", fn -> IO.puts("nested in") end)|

      turn = fn name ->
        ~s"""
        Gatehouse.HeavyRun.turn(#{inspect(name)}, fn ->
          case File.mkdir(#{inspect(inside)}) do
            :ok -> IO.puts("#{name} alone")
            {:error, _} -> IO.puts("#{name} OVERLAP")
          end
          Process.sleep(1_500)
          File.rmdir(#{inspect(inside)})
        end)
        """
      end

      run =
        beam(~s"""
        Gatehouse.HeavyRun.hold("run", fn ->
          #{child.(nested_hold)}
          [one, two] = [
            Task.async(fn -> #{child.(turn.("one"))} end),
            Task.async(fn -> #{child.(turn.("two"))} end)
          ]
          Task.await(one, 60_000)
          Task.await(two, 60_000)
          IO.puts("run out")
        end)
        """)

      heard(run, "nested in")
      lines = collect(run, "run out", [])
      assert Enum.count(lines, &(&1 =~ "alone")) == 2
      refute Enum.any?(lines, &(&1 =~ "OVERLAP"))
    end

    @tag subject: "testing/FR-935/S4"
    test "testing/FR-935/S4 turns outside any run take the machine's port, one at a time" do
      test = self()

      first =
        Task.async(fn ->
          HeavyRun.turn("first", fn ->
            send(test, :first_in)

            receive do
              :leave -> :ok
            end
          end)
        end)

      assert_receive :first_in, 5_000
      assert {:error, :eaddrinuse} = :gen_tcp.listen(port_number(), ip: {127, 0, 0, 1})

      capture_io(:stderr, fn ->
        second = Task.async(fn -> HeavyRun.turn("second", fn -> send(test, :second_in) end) end)
        refute_receive :second_in, 1_200
        send(first.pid, :leave)
        Task.await(first)
        assert_receive :second_in, 5_000
        Task.await(second)
      end)
    end
  end

  defp collect(%{port: port} = beam, last, lines) do
    receive do
      {^port, {:data, {:eol, line}}} ->
        if line =~ last, do: [line | lines], else: collect(beam, last, [line | lines])

      {^port, {:exit_status, status}} ->
        flunk("run exited #{status}:\n#{Enum.join(Enum.reverse(lines), "\n")}")
    after
      60_000 -> flunk("no #{last}:\n#{Enum.join(Enum.reverse(lines), "\n")}")
    end
  end

  describe "testing/FR-935/S5" do
    @tag subject: "testing/FR-935/S5"
    test "testing/FR-935/S5 a token left by a dead holder waits for the next run", %{
      tmp_dir: dir
    } do
      killed = holder("dead", Path.join(dir, "never"))
      heard(killed, "in")

      record = Path.join(dir, "gatehouse/heavy-#{port_number()}")
      %{"token" => token} = record |> File.read!() |> JSON.decode!()
      {_, 0} = System.cmd("kill", ["-9", to_string(killed.pid)])

      release = Path.join(dir, "release")
      next = holder("next", release)
      heard(next, "in")

      System.put_env("GATEHOUSE_HEAVY_RUN", token)
      test = self()

      capture_io(:stderr, fn ->
        orphan = Task.async(fn -> HeavyRun.turn("orphan", fn -> send(test, :orphan_in) end) end)
        refute_receive :orphan_in, 1_500
        File.write!(release, "")
        assert_receive :orphan_in, 10_000
        Task.await(orphan)
      end)
    end
  end

  describe "testing/FR-935/S6" do
    defmodule Table do
      @behaviour Gatehouse.Tests.Lanes.Table

      @impl true
      def base_lanes, do: [{"fake", "", {:script, "./fake.sh"}, []}]

      @impl true
      def split(_name), do: :single

      @impl true
      def named_lanes("fake", _args), do: base_lanes()
    end

    defmodule Gate do
      def steps(:prepush),
        do: [
          %Gatehouse.Step{
            name: "fake",
            run: fn _argv -> File.write!("prepush-ran", "") end,
            fix: {:edit, "x"}
          }
        ]

      def steps(:other), do: steps(:prepush)
    end

    defp held_by_another(dir) do
      release = Path.join(dir, "release")
      first = holder("another run", release)
      heard(first, "in")
      release
    end

    defp fake_lane_project(dir) do
      script = Path.join(dir, "fake.sh")
      File.write!(script, "#!/bin/sh\necho ran >> ran\n")
      File.chmod!(script, 0o755)
    end

    @tag subject: "testing/FR-935/S6"
    test "testing/FR-935/S6 mix test.lanes waits, with or without --full's recording", %{
      tmp_dir: dir
    } do
      fake_lane_project(dir)
      release = held_by_another(dir)
      test = self()

      capture_io(:stderr, fn ->
        lanes =
          Task.async(fn ->
            Mix.shell(Mix.Shell.Process)
            Lanes.main([], root: dir, table: Table, compile: false)
            send(test, :lanes_out)
          end)

        refute_receive :lanes_out, 1_500
        refute File.exists?(Path.join(dir, "ran"))

        File.write!(release, "")
        assert_receive :lanes_out, 30_000
        Task.await(lanes, 30_000)
      end)

      assert File.read!(Path.join(dir, "ran")) == "ran\n"
    end

    @tag subject: "testing/FR-935/S6"
    test "testing/FR-935/S6 a dry run and a lane set do not wait", %{tmp_dir: dir} do
      fake_lane_project(dir)
      release = held_by_another(dir)

      assert :ok = Lanes.main(["--dry-run"], root: dir, table: Table)
      assert :ok = Lanes.main(["--set", "fake"], root: dir, table: Table, compile: false)
      assert File.read!(Path.join(dir, "ran")) == "ran\n"
      File.write!(release, "")
    end

    @tag subject: "testing/FR-935/S6"
    test "testing/FR-935/S6 mix prepush waits and a run of another gate does not", %{
      tmp_dir: dir
    } do
      File.mkdir_p!(Path.join(dir, "_build"))
      File.cd!(dir)
      on_exit(fn -> File.cd!(Application.app_dir(:gatehouse, "../../../..")) end)
      Application.put_env(:gatehouse, :root, dir)
      on_exit(fn -> Application.delete_env(:gatehouse, :root) end)
      config = [gates: Gate]

      release = held_by_another(dir)
      test = self()

      assert Gatehouse.Gates.main(:other, config)
      File.rm!("prepush-ran")

      capture_io(:stderr, fn ->
        prepush =
          Task.async(fn ->
            Mix.shell(Mix.Shell.Process)
            Gatehouse.Gates.main(:prepush, config)
            send(test, :prepush_out)
          end)

        refute_receive :prepush_out, 1_500
        refute File.exists?("prepush-ran")

        File.write!(release, "")
        assert_receive :prepush_out, 30_000
        Task.await(prepush, 30_000)
      end)

      assert File.exists?("prepush-ran")
    end

    @tag subject: "testing/FR-935/S6"
    test "testing/FR-935/S6 mix gatehouse.heavy waits, marks its children and exits with their status",
         %{tmp_dir: dir} do
      Mix.Tasks.Gatehouse.Heavy.run(["--", "true"])

      assert {:shutdown, 3} =
               catch_exit(Mix.Tasks.Gatehouse.Heavy.run(["--", "/bin/sh", "-c", "exit 3"]))

      assert_raise Mix.Error, ~r/no executable/, fn ->
        Mix.Tasks.Gatehouse.Heavy.run(["--", "no-such-command-here"])
      end

      assert_raise Mix.Error, ~r/usage/, fn -> Mix.Tasks.Gatehouse.Heavy.run(["--"]) end

      mark = Path.join(dir, "mark")
      script = ~s(test -n "$GATEHOUSE_HEAVY_RUN" && touch #{mark})

      capture_io(fn -> Mix.Tasks.Gatehouse.Heavy.run(["--", "/bin/sh", "-c", script]) end)
      assert File.exists?(mark)
    end
  end
end
