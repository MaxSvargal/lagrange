# protects: the converge installs the prepush helper, writes the settings and the clone only for a repository marked prepush, a start prints the paths and runs the chain on the sha of the branch with the clone following the mirror (deployment/FR-256/S1, S2), the run reads the products from the host mirrors (deployment/FR-256/canary-mirrors), and the settings hold the heavy count (deployment/FR-257/S1)
# protects: a prepush unit keeps going past a red unless its settings say 0, which a run started with --keep-going, kept through the queue, or --nightly overrides, and a settings file without the key keeps going too (deployment/FR-257/S2 to S4, testing/FR-1832)
# protects: a declared `lagrange_loop_canary_products` reaches the prepush run as LAGRANGE_CANARY_PRODUCTS, none is set without it, and a value that is not a list of names is refused (deployment/FR-413/S1 to S3)
defmodule LagrangeHost.LoopHostPrepushCanaryTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase
  import LagrangeHost.LoopHostPrepushCase

  @marked [%{"name" => "demo", "branch" => "develop", "prepush" => true}]
  @plain [%{"name" => "demo", "branch" => "develop"}]

  setup_all do
    once(__MODULE__, fn dir ->
      seed_mirror(dir)
      {_, 0} = converge(dir, @marked)
      %{}
    end)
  end

  # The keep-going value each `mix prepush` (or `mix gatehouse.run prepush`) and `mix test.tiers` ran with.
  defp kept(dir, step) do
    for line <- log_lines(dir),
        [_, keep] <- [
          Regex.run(~r/^mix (?:gatehouse\.run )?#{step}(?: --\S+)* in .* keep=(\S*) /, line)
        ],
        do: keep
  end

  # What the heavy-run queue does once a seat is free: it runs the command it stored.
  defp admit(dir) do
    [cmd | args] =
      dir |> Path.join("queue/q1.cmd") |> File.read!() |> String.split("\n", trim: true)

    System.cmd(cmd, args,
      stderr_to_stdout: true,
      env: [
        {"HOME", home(dir)},
        {"GIT_CONFIG_GLOBAL", "/dev/null"},
        {"GIT_CONFIG_SYSTEM", "/dev/null"},
        {"STUB_HOMES", Path.join(dir, "homes")},
        {"STUB_LOG", Path.join(dir, "log")},
        {"STUB_ACTIVE", Path.join(dir, "active")},
        {"STUB_MIX_FAIL", Path.join(dir, "mix_fails")},
        {"LAGRANGE_PREPUSH_POLL", "0.1"},
        {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  # The settings with keep-going 0, the proof stopping at its first red.
  defp stopping(dir),
    do:
      String.replace(
        File.read!(settings(dir)),
        ~r/^PREPUSH_KEEP_GOING=.*$/m,
        "PREPUSH_KEEP_GOING=0"
      )

  describe "deployment/FR-256/S1" do
    @describetag scenario: "deployment/FR-256/S1"

    test "the converge installs the helper, writes the settings and the clone, and settles",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      {out, 0} = converge(dir, @marked)

      assert File.exists?(Path.join(dir, "bin/lagrange-prepush")), out
      body = File.read!(settings(dir))
      assert body =~ "PREPUSH_CLONE=#{clone(dir)}", body
      assert body =~ "PREPUSH_LOGS=#{logs(dir)}", body
      assert body =~ "PREPUSH_AS=#{Path.join(dir, "bin/lagrange-as")}", body
      {uid, 0} = System.cmd("id", ["-u"])
      assert body =~ "PREPUSH_DOCKER_HOST=unix:///run/user/#{String.trim(uid)}/docker.sock", body
      assert File.dir?(Path.join(clone(dir), ".git"))
      assert File.dir?(logs(dir))
      assert body =~ "PREPUSH_SEATS=2", body

      {out, 0} = converge(dir, @marked)
      assert out =~ "changed=0", out
    end

    test "a repository not marked prepush gets no settings and no clone", %{tmp_dir: dir} do
      seed_mirror(dir)
      {out, 0} = converge(dir, @plain)

      refute File.exists?(settings(dir)), out
      refute File.exists?(clone(dir)), out
    end
  end

  describe "deployment/FR-256/S2" do
    @describetag scenario: "deployment/FR-256/S2"
    setup :ready

    test "a start prints the paths, and the unit runs the chain on the sha of the branch",
         %{tmp_dir: dir, sha: sha, short: short} do
      File.mkdir_p!(Path.join(clone(dir), "deps"))
      File.write!(Path.join(clone(dir), "deps/keep"), "x")
      File.write!(Path.join(clone(dir), "junk.txt"), "x")

      {out, 0} = helper(dir, ["develop"])

      assert out =~ "unit lagrange-prepush-#{short}", out
      assert out =~ "log #{logs(dir)}/prepush-#{short}.log", out
      assert out =~ "exit #{logs(dir)}/prepush-#{short}.exit", out

      assert dir |> logs() |> Path.join("prepush-#{short}.exit") |> File.read!() |> String.trim() ==
               "0"

      lines = log_lines(dir)

      assert Enum.any?(
               lines,
               &(&1 =~ "systemd-run unit=lagrange-prepush-#{short} in #{clone(dir)}")
             )

      deps =
        Enum.find_index(
          lines,
          &(&1 =~ ~r/^mix deps.get .* at #{sha} docker=unix:\/\/\/run\/user\//)
        )

      gate =
        Enum.find_index(lines, &(&1 =~ ~r/^mix gatehouse.run prepush .* at #{sha} docker=unix:/))

      assert deps && gate && deps < gate, Enum.join(lines, "\n")
      assert git(~w(rev-parse --abbrev-ref HEAD), cd: clone(dir)) == "HEAD"
      refute File.exists?(Path.join(clone(dir), "junk.txt"))
      assert File.exists?(Path.join(clone(dir), "deps/keep"))
    end

    test "the clone's branches follow the mirror, so the gates diff against the base it holds now",
         %{tmp_dir: dir, mirror: mirror, sha: sha} do
      moved =
        git(["commit-tree", "#{sha}^{tree}", "-p", sha, "-m", "base moved"], cd: mirror)

      git(["update-ref", "refs/heads/develop", moved], cd: mirror)

      {_out, 0} = helper(dir, ["develop"])

      assert git(~w(rev-parse refs/heads/develop), cd: clone(dir)) == moved
    end

    test "an explicit sha names the unit and is the commit proved", %{tmp_dir: dir, sha: sha} do
      {out, 0} = helper(dir, ["develop", sha])

      assert out =~ "unit lagrange-prepush-#{String.slice(sha, 0, 8)}", out
      assert git(~w(rev-parse HEAD), cd: clone(dir)) == sha
    end
  end

  describe "deployment/FR-256/canary-mirrors" do
    @describetag subject: "deployment/FR-256/canary-mirrors"
    setup :ready

    test "the prepush run reads the products from the host mirrors, not their declared addresses",
         %{tmp_dir: dir} do
      mirrors = Path.join(dir, "srv/git")
      assert File.read!(settings(dir)) =~ "PREPUSH_MIRRORS=#{mirrors}\n"

      {_, 0} = helper(dir, ["develop"])

      assert Enum.any?(
               log_lines(dir),
               &(&1 =~ ~r/^mix gatehouse.run prepush .* mirrors=#{mirrors} heavy=2$/)
             )
    end
  end

  describe "deployment/FR-256/vm-ceiling" do
    @describetag subject: "deployment/FR-256/vm-ceiling"

    test "the ceiling of a row reaches the gate, and a row without one sets none",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      {out, rc} = converge(dir, @marked)
      assert rc == 0, out
      refute File.read!(settings(dir)) =~ "PREPUSH_VM_CEILING"

      [row] = @marked
      {out, 0} = converge(dir, [Map.put(row, "prepush_vm_ceiling", 7000)])
      assert File.read!(settings(dir)) =~ "PREPUSH_VM_CEILING=7000\n", out
      {_, 0} = helper(dir, ["develop"])
      assert "vm-ceiling 7000" in log_lines(dir)
    end
  end

  describe "deployment/FR-413/S1" do
    @describetag scenario: "deployment/FR-413/S1"

    test "a declared list reaches the settings and the prepush run", %{tmp_dir: dir} do
      seed_mirror(dir)
      {out, 0} = converge(dir, @marked, %{"lagrange_loop_canary_products" => ["reelsberry"]})

      assert File.read!(settings(dir)) =~ "PREPUSH_CANARY_PRODUCTS=reelsberry\n", out
      {_, 0} = helper(dir, ["develop"])
      assert "canary-products reelsberry" in log_lines(dir)
    end
  end

  describe "deployment/FR-413/S2" do
    @describetag scenario: "deployment/FR-413/S2"
    setup :ready

    test "no declaration writes no line and sets no variable", %{tmp_dir: dir} do
      refute File.read!(settings(dir)) =~ "PREPUSH_CANARY_PRODUCTS"
      {_, 0} = helper(dir, ["develop"])
      lines = log_lines(dir)
      assert Enum.any?(lines, &String.starts_with?(&1, "mix gatehouse.run prepush "))
      refute Enum.any?(lines, &String.starts_with?(&1, "canary-products"))
    end
  end

  describe "deployment/FR-413/S3" do
    @describetag scenario: "deployment/FR-413/S3"

    test "a list that is not names is refused, naming the variable" do
      assert {:error, message} = LagrangeHost.LoopRows.canary_products("reelsberry", "loop.yml")
      assert message =~ "lagrange_loop_canary_products"
      assert :ok = LagrangeHost.LoopRows.canary_products(["reelsberry"], "loop.yml")
      assert :ok = LagrangeHost.LoopRows.canary_products(nil, "loop.yml")
    end
  end

  describe "deployment/FR-257/S1" do
    @describetag scenario: "deployment/FR-257/S1"
    setup :ready

    test "the settings hold the heavy count and the prepush unit runs with it", %{tmp_dir: dir} do
      assert File.read!(settings(dir)) =~ "PREPUSH_HEAVY_RUNS=2"

      {_, 0} = helper(dir, ["develop"])
      assert Enum.any?(log_lines(dir), &(&1 =~ ~r/^mix gatehouse.run prepush .* heavy=2$/))
    end
  end

  describe "deployment/FR-257/S2" do
    @describetag scenario: "deployment/FR-257/S2"
    setup :ready

    test "a queued run started with --keep-going keeps going once admitted, a plain one on settings of 0 stops",
         %{tmp_dir: dir, sha: sha} do
      File.write!(settings(dir), stopping(dir) <> "PREPUSH_QUEUE=fakeq\n")
      queue = [{"STUB_Q", Path.join(dir, "queue")}]

      {out, 0} = helper(dir, ["--keep-going", "develop", sha], queue)
      assert out =~ "queued q1", out
      assert kept(dir, "prepush") == [], "the start ran no unit before the queue admitted it"
      {out, 0} = admit(dir)
      assert kept(dir, "prepush") == ["1"], out

      File.rm!(Path.join(dir, "log"))
      {out, 0} = helper(dir, ["develop", sha], queue)
      assert out =~ "queued q1", out
      {out, 0} = admit(dir)
      assert kept(dir, "prepush") == ["0"], out
    end
  end

  describe "deployment/FR-257/S3" do
    @describetag scenario: "deployment/FR-257/S3"
    setup :ready

    test "the settings keep going and so does the prepush unit, also when they hold no key",
         %{tmp_dir: dir, sha: sha} do
      body = File.read!(settings(dir))
      assert body =~ ~r/^PREPUSH_KEEP_GOING=1$/m, body

      {_, 0} = helper(dir, ["develop", sha])
      assert kept(dir, "prepush") == ["1"]

      File.write!(settings(dir), String.replace(body, ~r/^PREPUSH_KEEP_GOING=.*\n/m, ""))
      File.rm!(Path.join(dir, "log"))
      {_, 0} = helper(dir, ["develop", sha])
      assert kept(dir, "prepush") == ["1"]
    end
  end

  describe "deployment/FR-257/S4" do
    @describetag scenario: "deployment/FR-257/S4"
    setup :ready

    test "a nightly run keeps going through the prepush and the tiers", %{tmp_dir: dir, sha: sha} do
      File.write!(settings(dir), stopping(dir))

      {_, 0} = helper(dir, ["develop", sha, "--nightly"])
      assert kept(dir, "prepush") == ["1"]
      assert kept(dir, "test.tiers") == ["1"]
    end
  end
end
