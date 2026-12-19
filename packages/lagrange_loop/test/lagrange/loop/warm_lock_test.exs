# protects: coding-loop/FR-10321 one writer per key: a key's lock is never held by two takers at
# once, among 16 OS processes whose holders are SIGKILLed while they hold it, and a lock whose
# holder died, OS process or Erlang process, is taken again
defmodule Lagrange.Loop.WarmLockTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Warm

  @worker ~S"""
  [warm, log, rounds] = System.argv()
  me = System.pid()

  for _ <- 1..String.to_integer(rounds) do
    Lagrange.Loop.Warm.ensure(
      warm,
      "k",
      fn _dir ->
        File.write!(log, "enter #{me}\n", [:append])
        Process.sleep(:rand.uniform(10))
        File.write!(log, "leave #{me}\n", [:append])
        {:error, :again}
      end,
      wait_ms: 1
    )
  end
  """

  @kills 6

  @tag scenario: "coding-loop/FR-10321/S1"
  @tag timeout: 240_000
  test "16 OS processes, holders SIGKILLed while they hold it, never hold a key's lock at once",
       %{dir: dir} do
    warm = Path.join(dir, "warm")
    File.mkdir_p!(warm)
    log = Path.join(dir, "log")
    File.write!(log, "")
    {dead, 0} = System.cmd("sh", ["-c", "echo $$"])
    File.write!(Path.join(warm, "k.lock"), String.trim(dead))

    pa =
      for m <- [Warm, Gatehouse.Worktrees.Add, Lagrange.Env],
          do: ["-pa", Path.dirname(:code.which(m))]

    elixir = System.find_executable("elixir")

    ports =
      for _ <- 1..16 do
        Port.open({:spawn_executable, elixir}, [
          :binary,
          :exit_status,
          args: ["--erl", "+S 1"] ++ List.flatten(pa) ++ ["-e", @worker, warm, log, "12"]
        ])
      end

    kill_holders(log, ports, @kills)

    assert check!(log) >= 16
  end

  @tag scenario: "coding-loop/FR-10321/S2"
  test "a lock is free once its Erlang holder is killed, and a file naming a live pid holds nothing",
       %{dir: dir} do
    lock = Path.join(dir, "k.lock")
    test = self()

    holder =
      spawn(fn ->
        send(test, Warm.take_lock(lock))
        Process.sleep(:infinity)
      end)

    assert_receive :ok, 5_000
    assert File.read!(lock) == System.pid()
    assert Warm.take_lock(lock) == :busy

    Process.exit(holder, :kill)
    assert taken?(lock, 50)
    Warm.release_lock(lock)

    File.write!(lock, System.pid())
    assert Warm.take_lock(lock) == :ok
    Warm.release_lock(lock)
  end

  defp taken?(_lock, 0), do: false

  defp taken?(lock, tries) do
    Warm.take_lock(lock) == :ok or
      (
        Process.sleep(20)
        taken?(lock, tries - 1)
      )
  end

  # Until every worker exits: a holder seen in the log's last line is SIGKILLed, `kills` times.
  defp kill_holders(log, ports, kills) do
    receive do
      {port, {:exit_status, _}} ->
        if ports -- [port] != [], do: kill_holders(log, ports -- [port], kills)

      {_port, {:data, _}} ->
        kill_holders(log, ports, kills)
    after
      30 ->
        kills =
          with true <- kills > 0,
               "enter " <> pid <-
                 log |> File.read!() |> String.split("\n", trim: true) |> List.last() do
            File.write!(log, "kill #{pid}\n", [:append])
            System.cmd("kill", ["-KILL", pid], stderr_to_stdout: true)
            kills - 1
          else
            _ -> kills
          end

        kill_holders(log, ports, kills)
    end
  end

  # Each `enter` comes when no one is inside, or when the one inside was killed.
  defp check!(log) do
    {_inside, _killed, entered} =
      log
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.reduce({nil, MapSet.new(), 0}, fn line, {inside, killed, n} ->
        case String.split(line) do
          ["enter", p] ->
            assert inside == nil or inside in killed,
                   "#{p} took the lock while #{inside} held it"

            {p, killed, n + 1}

          ["leave", p] ->
            {if(inside == p, do: nil, else: inside), killed, n}

          ["kill", p] ->
            {inside, MapSet.put(killed, p), n}
        end
      end)

    entered
  end
end
