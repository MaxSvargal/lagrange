defmodule Lagrange.Loop.CliBuildLockTest do
  # protects: coding-loop/FR-509 loop commands started at once in one
  # checkout all finish without holding the build lock in their bodies or
  # compiling the product; status reads the change claims with one listing
  # and one fetch however many there are; a command that waits on the
  # build lock names the holder's pid and command line, again while it
  # waits, and runs once the holder is gone.
  use Lagrange.Loop.Case,
    async: false,
    reason: "the commands change the process cwd and PATH, and S1 and S3 hold the build lock"

  @claims 30

  # An in-process `compile` under the pushed product prunes the code paths it does not name.
  setup do
    paths = :code.get_path()
    on_exit(fn -> :code.set_path(paths) end)
  end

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
  # 2.5 s, as a claims remote over SSH does. Before it answers, it tries
  # Mix's lock on `key` for up to 5 s: a command whose own body waits on
  # the remote must not hold it. `held` records each time one did, and
  # `held.free` each time the lock was free.
  defp slow_remote!(dir, root, key) do
    pack = Path.join(dir, "slow-upload-pack")
    probe = Path.join(dir, "lock-probe.exs")
    held = Path.join(dir, "lock-held-in-a-body")

    File.write!(probe, """
    Mix.start()
    [key, held] = System.argv()
    try = Task.async(fn -> Mix.Sync.Lock.with_lock(key, fn -> :free end) end)

    case Task.yield(try, 5_000) do
      {:ok, :free} -> File.write!(held <> ".free", "free\\n", [:append])
      _ -> File.write!(held, "held\\n", [:append])
    end

    System.halt(0)
    """)

    File.write!(pack, """
    #!/bin/sh
    '#{System.find_executable("elixir")}' '#{probe}' '#{key}' '#{held}'
    sleep 2.5
    exec git upload-pack "$@"
    """)

    File.chmod!(pack, 0o755)
    git!(root, ["config", "remote.server.uploadpack", pack])
    held
  end

  # A run of `c` waiting on its ask, and an agent CLI stub that marks its
  # start, so an answer's effect can be seen.
  defp parked!(dir) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["2.1 Edit `lib/a.ex`"])}})

    {{:ok, :waiting, loop}, _script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip", "openspec/changes/c/scr/001-why.md" => "evidence"}}
      ])

    [run] = runs(loop)
    marker = Path.join(dir, "agent-started")
    cli = Path.join(dir, "stub-agent")
    File.write!(cli, "#!/bin/sh\ntouch '#{marker}'\n")
    File.chmod!(cli, 0o755)
    {root, String.slice(run.id, 0, 8), cli, marker}
  end

  defp command(root, args), do: File.cd!(root, fn -> command(args) end)

  defp command(args) do
    LagrangeTestKit.Shell.capture()

    try do
      Mix.Tasks.Lagrange.Loop.run(args)
      0
    rescue
      Mix.Error -> 1
    end
  end

  # Starts each of `commands` at once in `root`, and calls `during` while
  # they run. The working directory is the process's, so it changes once
  # around all of them: a command that ends first must not move the others.
  defp at_once(root, commands, during) do
    File.cd!(root, fn ->
      tasks = for args <- commands, do: Task.async(fn -> command(args) end)
      during.()
      Task.yield_many(tasks, 60_000)
    end)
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
    for task <- ~w(compile compile.all), do: Mix.Task.reenable(task)
  end

  @tag scenario: "coding-loop/FR-509/S1"
  @tag timeout: 120_000
  test "status, inbox, log and an answer at once finish within 60 seconds, the lock free",
       %{dir: dir} do
    {root, short, cli, marker} = parked!(dir)
    remote = shared!(dir, root)
    for n <- 1..@claims, do: plant!(dir, remote, "c#{n}")
    key = File.cd!(root, fn -> Mix.Project.build_path() end)
    held = slow_remote!(dir, root, key)
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_PERSON" => "ann"})

    commands = [
      ["status"],
      ["inbox"],
      ["log"],
      ["answer", short, "use the sku", "--agent-cli", cli]
    ]

    results = at_once(root, commands, fn -> :ok end)
    refute File.exists?(held), "a command held the build lock while its body waited on the remote"
    assert File.read!(held <> ".free") =~ "free", "no command reached the remote"

    assert Enum.all?(results, &match?({_, {:ok, 0}}, &1)),
           "not every command exited 0 within 60 s: #{inspect(results)}"

    out = output()
    assert out =~ "c#{@claims}: claimed by lane/c#{@claims} on elsewhere"
    assert out =~ "run #{short}: answer recorded"
    refute File.exists?(marker)
  end

  # guards: coding-loop/FR-509 a command that waits on the build lock
  # names the holder and runs once it is gone.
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
        config_path: Path.join(dir, "config/config.exs"),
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

  @tag scenario: "coding-loop/FR-509/S2"
  @tag timeout: 120_000
  test "status and inbox at once in a stale checkout compile none of its sources", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    product!(dir)

    assert [{_, {:ok, 0}}, {_, {:ok, 0}}] = at_once(root, [["status"], ["inbox"]], fn -> :ok end)
    refute_received :product_compiled
  end

  # guards: coding-loop/FR-509 a product whose config names an Ash custom
  # expression of its own, absent from its last build, still runs a command.
  @tag timeout: 120_000
  test "a custom expression the product's build lacks answers no name", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    product!(dir)

    absent =
      Module.concat([LagrangeLoopFixtureProduct, "Expr#{System.unique_integer([:positive])}"])

    LagrangeTestKit.State.global_config(:ash, custom_expressions: [absent])
    recompile!()

    assert command(root, ["status"]) == 0
    assert Enum.find([absent], &(&1.name() == :custom_eq)) == nil
  end

  # guards: coding-loop/FR-509 a checkout moved ahead of its build, whose
  # runtime.exs calls a function the build lacks, still runs every command.
  @tag timeout: 120_000
  test "a runtime.exs that calls a function the build lacks stops no command", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    product!(dir)
    File.mkdir_p!(Path.join(dir, "config"))

    File.write!(Path.join(dir, "config/runtime.exs"), """
    import Config
    for {k, v} <- Mix.Tasks.Lagrange.Loop.from_env(System.get_env()), do: config(:product, k, v)
    """)

    recompile!()
    assert command(root, ["status"]) == 0

    LagrangeTestKit.Shell.capture()
    File.cd!(root, fn -> Mix.Tasks.Lagrange.Loop.command(["status"], read_only: true) end)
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
