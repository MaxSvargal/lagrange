defmodule Lagrange.Loop.CliBuildLockTest do
  # protects: coding-loop/FR-509 loop commands started at once in one
  # checkout all finish: status reads the change claims with one listing
  # and one fetch however many there are, and a command that waits on the
  # build lock names the holder's pid and command line, again while it
  # waits, and runs once the holder is gone.
  use Lagrange.Loop.Case,
    async: false,
    reason: "the commands change the process cwd and PATH, and S2 and S3 hold the build lock"

  alias Lagrange.Loop.Store.Loop

  @claims 30

  defp shared!(dir, root) do
    remote = Path.join(dir, "shared.git")
    git!(dir, ["init", "-b", "main", "-q", "--bare", remote])
    git!(root, ["remote", "add", "server", remote])
    git!(root, ["push", "-q", "server", "main"])
    remote
  end

  defp plant!(dir, remote, change) do
    time = DateTime.utc_now() |> DateTime.to_iso8601()
    file = Path.join(dir, "blob-#{change}")
    File.write!(file, Enum.join(["lane/#{change}", "elsewhere", dir, time, "n"], "\n") <> "\n")
    sha = git!(dir, ["--git-dir", remote, "hash-object", "-w", file])
    git!(dir, ["--git-dir", remote, "update-ref", "refs/claims/#{change}", sha])
  end

  # The remote `server` of `root` answers each listing and fetch after
  # 2.5 s, as a claims remote over SSH does.
  defp slow_remote!(dir, root) do
    pack = Path.join(dir, "slow-upload-pack")
    File.write!(pack, "#!/bin/sh\nsleep 2.5\nexec git upload-pack \"$@\"\n")
    File.chmod!(pack, 0o755)
    git!(root, ["config", "remote.server.uploadpack", pack])
  end

  defp command(root, args) do
    LagrangeTestKit.Shell.capture()

    try do
      File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.run(args) end)
      0
    rescue
      Mix.Error -> 1
    end
  end

  defp output(acc \\ []) do
    receive do
      {:mix_shell, _kind, [text]} -> output([text | acc])
    after
      0 -> acc |> Enum.reverse() |> Enum.join("\n")
    end
  end

  defp said(acc \\ []) do
    receive do
      {:said, text} -> said([text | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  # An OS process that takes Mix's lock on `key` and holds it for `ms`, or
  # until its standard input closes when `ms` is nil.
  defp hold!(key, ms) do
    script = """
    Mix.start()
    [key, ms] = System.argv()
    Mix.Sync.Lock.with_lock(key, fn ->
      IO.puts("held " <> System.pid())
      if ms == "nil", do: IO.read(:eof), else: Process.sleep(String.to_integer(ms))
    end)
    """

    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        args: ["-e", script, key, inspect(ms)]
      ])

    assert_receive {^port, {:data, "held " <> pid}}, 30_000
    {port, String.trim(pid)}
  end

  # The command's own compile, made to run again so it meets the lock.
  defp recompile! do
    for task <- ~w(app.config compile compile.all), do: Mix.Task.reenable(task)
  end

  @tag scenario: "coding-loop/FR-509/S1"
  @tag timeout: 120_000
  test "status, inbox and log at once finish within 60 seconds", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    remote = shared!(dir, root)
    for n <- 1..@claims, do: plant!(dir, remote, "c#{n}")

    Ash.create!(
      Loop,
      %{repo_root: root, changes: ["c"], base: "main", kind: "code", owner: "1"},
      action: :start
    )

    slow_remote!(dir, root)

    tasks =
      for args <- [["status"], ["inbox"], ["log"]], do: Task.async(fn -> command(root, args) end)

    results = Task.yield_many(tasks, 60_000)

    assert Enum.all?(results, &match?({_, {:ok, 0}}, &1)),
           "not every command exited 0 within 60 s: #{inspect(results)}"

    out = output()
    assert out =~ "c#{@claims}: claimed by lane/c#{@claims} on elsewhere"
    refute out =~ "waiting for the build lock"
  end

  @tag scenario: "coding-loop/FR-509/S2"
  @tag timeout: 120_000
  test "a command behind a compile waits for it and then runs", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    # The key as the command sees it: Mix keys the lock on the build path
    # under the working directory, the checkout in the CLI.
    key = File.cd!(root, fn -> Mix.Project.build_path() end)
    {port, pid} = hold!(key, 3_000)
    recompile!()

    assert command(root, ["status"]) == 0
    out = output()
    # Mix's own wait line names the pid in parentheses; the report names
    # it with the holder's command line.
    assert out =~ "waiting for the build lock of #{key}, held by process #{pid}: "
    assert out =~ "Mix.Sync.Lock.with_lock"
    assert_receive {^port, {:exit_status, 0}}, 30_000
  end

  defmodule Product do
    @moduledoc false
    def project do
      dir = :persistent_term.get({__MODULE__, :dir})

      [
        app: :lagrange_loop_fixture_product,
        version: "0.1.0",
        compilers: [:fixture_probe],
        build_path: Path.join(dir, "_build"),
        prune_code_paths: false
      ]
    end
  end

  defmodule :"Elixir.Mix.Tasks.Compile.FixtureProbe" do
    @moduledoc false
    use Mix.Task.Compiler

    @impl true
    def run(_args) do
      send(:persistent_term.get({Product, :test}), :product_compiled)
      {:noop, []}
    end
  end

  # A product whose sources need compiling: its one compiler reports a run.
  defp product!(dir) do
    :persistent_term.put({Product, :dir}, dir)
    :persistent_term.put({Product, :test}, self())
    Mix.Project.push(Product, Path.join(dir, "mix.exs"))
    on_exit(fn -> Mix.Project.pop() end)
  end

  # guards: coding-loop/FR-509 (SCR-003) a loop command in a product
  # checkout whose sources moved does not compile the product
  @tag timeout: 120_000
  test "a loop command does not compile the product's sources", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    product!(dir)

    assert command(root, ["status"]) == 0
    refute_received :product_compiled
  end

  @tag scenario: "coding-loop/FR-509/S3"
  @tag timeout: 120_000
  test "a holder that does not move is named, again while it holds, then the lock is taken" do
    key = Mix.Project.build_path()
    {port, pid} = hold!(key, nil)
    test = self()

    waiter =
      Task.async(fn ->
        Lagrange.Loop.BuildLock.report(
          key,
          fn ->
            Mix.Sync.Lock.with_lock(key, fn ->
              Process.sleep(3_000)
              :ran
            end)
          end,
          say: &send(test, {:said, &1}),
          repeat: 2_000
        )
      end)

    assert_receive {:said, first}, 10_000
    assert first =~ "held by process #{pid}: "
    assert first =~ "Mix.Sync.Lock.with_lock"
    refute first =~ "process #{System.pid()}:"
    assert_receive {:said, again}, 10_000
    assert again =~ "held by process #{pid}"

    # Once the holder is gone this process holds the lock while `fun` runs,
    # past `repeat`: the report must not name it.
    Port.close(port)
    assert Task.await(waiter, 30_000) == :ran
    refute Enum.any?(said(), &(&1 =~ "process #{System.pid()}:"))
  end
end
