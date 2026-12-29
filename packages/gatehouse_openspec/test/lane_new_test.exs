defmodule Gatehouse.OpenSpec.LaneNewTest do
  # protects: a lane worktree is created, cloned from the invoking checkout and prepared in one command (testing/FR-1109); an overlapping claim creates nothing (coding-loop/FR-403)
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.IdClaims
  alias Gatehouse.OpenSpec.LaneNew

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    stub = Path.join(bin, "mix")

    File.write!(stub, """
    #!/usr/bin/env bash
    printf '%s %s\\n' "$(basename "$PWD")" "$*" >> "#{dir}/mix.log"
    if [ "$1" = deps.get ] && [ -n "${STUB_FAIL:-}" ]; then echo 'could not reach hex.pm'; exit 1; fi
    if [ "$1" = deps.get ] && [ -d deps ]; then cp mix.lock deps/fetched.lock; fi
    exit 0
    """)

    File.chmod!(stub, 0o755)

    main = Path.join(dir, "repo")
    config(main, [])
    put(main, "mix.exs", "")
    put(main, "mix.lock", "%{}\n")
    put(main, ".gitignore", "deps/\n_build/\n")
    git_init(main)
    commit(main, "init")
    put(main, "deps/dep_x/marker", "x")
    put(main, "_build/test/marker", "built")

    env = [{"PATH", bin <> ":" <> System.get_env("PATH")}]
    {:ok, main: main, env: env, log: Path.join(dir, "mix.log"), wt: Path.join(dir, "wt/one")}
  end

  @tag scenario: "testing/FR-1109/S1"
  test "a lane worktree is created, cloned from the checkout and prepared", ctx do
    assert {:ok, path} = LaneNew.create(ctx.main, "one", base: "main", dir: ctx.wt, env: ctx.env)
    assert path == ctx.wt
    assert File.read!(Path.join(path, "deps/dep_x/marker")) == "x"
    assert File.read!(Path.join(path, "_build/test/marker")) == "built"
    assert File.exists?(Path.join(path, "_build/gatehouse_prepared"))

    # The warm step wrote the stamp for this lock, so the preparation fetches nothing (`testing/FR-1339`).
    refute File.read!(ctx.log) =~ "deps.get"
    assert File.read!(ctx.log) =~ "one gatehouse.githooks"

    {branch, 0} = System.cmd("git", ["-C", path, "branch", "--show-current"])
    assert String.trim(branch) == "lane/one"
  end

  @tag subject: "testing/FR-1109/linked-deps"
  test "lanes on two locks made from a checkout whose deps is a link get two deps of their own",
       ctx do
    git!(ctx.main, ["checkout", "-q", "-b", "bump"])
    put(ctx.main, "mix.lock", "%{bumped: true}\n")
    commit(ctx.main, "bump")
    git!(ctx.main, ["checkout", "-q", "main"])

    shared = Path.join(ctx.tmp_dir, "shared/deps")
    File.mkdir_p!(Path.dirname(shared))
    File.rename!(Path.join(ctx.main, "deps"), shared)
    File.ln_s!(shared, Path.join(ctx.main, "deps"))

    two = Path.join(ctx.tmp_dir, "wt/two")
    assert {:ok, _} = LaneNew.create(ctx.main, "one", base: "main", dir: ctx.wt, env: ctx.env)
    assert {:ok, _} = LaneNew.create(ctx.main, "two", base: "bump", dir: two, env: ctx.env)

    for wt <- [ctx.wt, two] do
      assert {:ok, %File.Stat{type: :directory}} = File.lstat(Path.join(wt, "deps"))
      assert File.read!(Path.join(wt, "deps/dep_x/marker")) == "x"
    end

    # Lane one's lock equals the checkout's: warmed, nothing fetched (`testing/FR-1339`).
    refute File.exists?(Path.join(ctx.wt, "deps/fetched.lock"))
    assert File.read!(Path.join(two, "deps/fetched.lock")) == "%{bumped: true}\n"
    refute File.exists?(Path.join(shared, "fetched.lock"))
  end

  @tag subject: "testing/FR-1109/package-builds"
  test "each package's deps and _build the lane holds are cloned with the root's", ctx do
    put(ctx.main, "packages/pkg/_build/test/lib/pkg/ebin/pkg.app", "pkg built")
    put(ctx.main, "packages/pkg/deps/dep_y/marker", "y")
    put(ctx.main, "packages/gone/_build/test/marker", "gone built")
    put(ctx.wt, "packages/pkg/mix.exs", "")
    put(ctx.wt, "packages/pkg/_build/test/stale", "stale")

    assert :ok = LaneNew.clone_in(ctx.main, ctx.wt)

    assert File.read!(Path.join(ctx.wt, "_build/test/marker")) == "built"
    assert File.read!(Path.join(ctx.wt, "deps/dep_x/marker")) == "x"
    pkg = Path.join(ctx.wt, "packages/pkg")
    assert File.read!(Path.join(pkg, "_build/test/lib/pkg/ebin/pkg.app")) == "pkg built"
    assert File.read!(Path.join(pkg, "deps/dep_y/marker")) == "y"
    refute File.exists?(Path.join(pkg, "_build/test/stale"))
    refute File.exists?(Path.join(ctx.wt, "packages/gone"))
  end

  defp with_assets(ctx) do
    put(ctx.main, "assets/package-lock.json", "{}\n")
    commit(ctx.main, "assets")
  end

  defp stub_npm(ctx, body) do
    File.write!(Path.join(ctx.tmp_dir, "bin/npm"), "#!/usr/bin/env bash\n#{body}\n")
    File.chmod!(Path.join(ctx.tmp_dir, "bin/npm"), 0o755)
  end

  @tag scenario: "testing/FR-1184/S1"
  test "a checkout's assets/node_modules is cloned into the lane", ctx do
    with_assets(ctx)
    put(ctx.main, "assets/node_modules/pkg/marker", "installed")
    stub_npm(ctx, "touch #{ctx.tmp_dir}/npm.ran")

    assert {:ok, path} = LaneNew.create(ctx.main, "one", base: "main", dir: ctx.wt, env: ctx.env)

    assert {:ok, %File.Stat{type: :directory}} =
             File.lstat(Path.join(path, "assets/node_modules"))

    assert File.read!(Path.join(path, "assets/node_modules/pkg/marker")) == "installed"
    refute File.exists?(Path.join(ctx.tmp_dir, "npm.ran"))
  end

  @tag scenario: "testing/FR-1184/S2"
  test "without a node_modules to clone, npm ci runs in the lane's assets", ctx do
    with_assets(ctx)
    stub_npm(ctx, ~s(printf '%s' "$*" > "$PWD/ran"))

    assert {:ok, path} = LaneNew.create(ctx.main, "one", base: "main", dir: ctx.wt, env: ctx.env)
    assert File.read!(Path.join(path, "assets/ran")) == "ci"
  end

  @tag scenario: "testing/FR-1184/S3"
  test "no npm is a note and the lane is still created", ctx do
    with_assets(ctx)
    stub_npm(ctx, "exit 127")

    note =
      ExUnit.CaptureIO.capture_io(:stderr, fn ->
        assert {:ok, path} =
                 LaneNew.create(ctx.main, "one", base: "main", dir: ctx.wt, env: ctx.env)

        assert File.dir?(path)
      end)

    assert note =~ "npm is not installed"
    assert note =~ "assets"
  end

  @tag scenario: "testing/FR-1184/S3"
  test "a failed npm ci is a note and the lane is still created", ctx do
    with_assets(ctx)
    stub_npm(ctx, "echo registry down; exit 1")

    note =
      ExUnit.CaptureIO.capture_io(:stderr, fn ->
        assert {:ok, _} = LaneNew.create(ctx.main, "one", base: "main", dir: ctx.wt, env: ctx.env)
      end)

    assert note =~ "npm ci failed"
    assert note =~ "registry down"
  end

  defp git!(dir, args) do
    {out, status} = System.cmd("git", ["-C", dir | args], stderr_to_stdout: true)
    assert status == 0, out
  end

  @tag scenario: "testing/FR-1109/S1"
  test "the default directory is <repo>-wt/NAME beside the main checkout", ctx do
    assert LaneNew.default_dir(ctx.main, "one") ==
             Path.join(Path.dirname(ctx.main), "repo-wt/one")
  end

  @tag scenario: "testing/FR-1109/S2"
  test "an existing branch or directory is refused and nothing is created", ctx do
    assert {:ok, _} = LaneNew.create(ctx.main, "one", base: "main", dir: ctx.wt, env: ctx.env)

    other = Path.join(ctx.tmp_dir, "wt/other")
    assert {:error, branch_msg} = LaneNew.create(ctx.main, "one", base: "main", dir: other)
    assert branch_msg =~ "branch lane/one already exists"
    refute File.exists?(other)

    assert {:error, dir_msg} = LaneNew.create(ctx.main, "two", base: "main", dir: ctx.wt)
    assert dir_msg =~ "#{ctx.wt} already exists"

    {out, 0} = System.cmd("git", ["-C", ctx.main, "branch", "--list", "lane/two"])
    assert out == ""
  end

  @tag scenario: "testing/FR-1109/S3"
  test "a failed preparation names the worktree and keeps it", ctx do
    git!(ctx.main, ["checkout", "-q", "-b", "bump"])
    put(ctx.main, "mix.lock", "%{bumped: true}\n")
    commit(ctx.main, "bump")
    git!(ctx.main, ["checkout", "-q", "main"])
    env = [{"STUB_FAIL", "1"} | ctx.env]
    assert {:error, msg} = LaneNew.create(ctx.main, "one", base: "bump", dir: ctx.wt, env: env)
    assert msg =~ ctx.wt
    assert msg =~ "mix deps.get"
    assert File.dir?(ctx.wt)
  end

  @tag scenario: "coding-loop/FR-241/S7"
  test "a lane created for a change claims it, and a taken change creates nothing", ctx do
    remote = Path.join(ctx.tmp_dir, "shared.git")
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q", "--bare", remote])
    {_, 0} = System.cmd("git", ["-C", ctx.main, "remote", "add", "server", remote])
    assert :ok = IdClaims.claim(ctx.main, "server", "d", "lane/other", "refs/claims/")

    assert {:ok, _} =
             LaneNew.create(ctx.main, "a", base: "local", dir: ctx.wt, env: ctx.env, change: "c")

    assert IdClaims.holder(ctx.main, "server", "c", "refs/claims/") =~ ~r/^lane\/a on /

    other = Path.join(ctx.tmp_dir, "wt/b")

    assert {:error, msg} =
             LaneNew.create(ctx.main, "b", base: "local", dir: other, env: ctx.env, change: "d")

    assert msg =~ "lane/other on "
    refute File.exists?(other)
    {out, 0} = System.cmd("git", ["-C", ctx.main, "branch", "--list", "lane/b"])
    assert out == ""

    third = Path.join(ctx.tmp_dir, "wt/c")

    assert {:error, msg} =
             LaneNew.create(ctx.main, "c", base: "nothing", dir: third, env: ctx.env, change: "e")

    assert msg =~ "git worktree add failed"
    assert IdClaims.holder(ctx.main, "server", "e", "refs/claims/") == nil
  end

  defmodule RefusingSection do
    @moduledoc false
    @behaviour Gatehouse.Config.Section

    @impl true
    def key, do: :refusing

    @impl true
    def validate(section), do: section

    @impl true
    def lane_claim(_root, change, branch), do: {:error, "#{change} overlaps for #{branch}"}
  end

  @tag subject: "coding-loop/FR-403/lane-new-asks-the-section"
  test "the section that holds the claims refuses the lane before anything is created", ctx do
    put(ctx.main, ".gatehouse.exs", "[extensions: [#{inspect(RefusingSection)}]]")

    assert {:error, msg} =
             LaneNew.create(ctx.main, "a", base: "local", dir: ctx.wt, env: ctx.env, change: "c")

    assert msg =~ "c overlaps for lane/a; nothing created"
    refute File.exists?(ctx.wt)
    assert {"", 0} = System.cmd("git", ["-C", ctx.main, "branch", "--list", "lane/a"])
  end

  defmodule LoopSection do
    @moduledoc false
    @behaviour Gatehouse.Config.Section

    @impl true
    def key, do: :looping

    @impl true
    def validate(section), do: section

    @impl true
    def lane_claim(_root, _change, _branch), do: :ok

    @impl true
    def loop_tasks(_root, change), do: ["#{change} 1.2 running", "#{change} 2.1 converged"]
  end

  @tag subject: "coding-loop/FR-241/lane-brief-names-the-loop-tasks"
  test "a lane for a change the loop works on records the loop's tasks in its report", ctx do
    put(ctx.main, ".gatehouse.exs", "[extensions: [#{inspect(LoopSection)}]]")
    commit(ctx.main, "section")

    out =
      ExUnit.CaptureIO.capture_io(fn ->
        assert {:ok, path} =
                 LaneNew.create(ctx.main, "a",
                   base: "local",
                   dir: ctx.wt,
                   env: ctx.env,
                   change: "c"
                 )

        assert %{"loop_tasks" => ["c 1.2 running", "c 2.1 converged"]} =
                 Gatehouse.LaneReport.read(path)
      end)

    assert out =~ "the loop runs these; do not do them"
  end

  defmodule QueueSection do
    @moduledoc false
    @behaviour Gatehouse.Config.Section

    @impl true
    def key, do: :queueing

    @impl true
    def validate(section), do: section

    @impl true
    def lane_changes(_root, "rsspeed"), do: {:ok, ["263-speed", "255-gates"]}
    def lane_changes(_root, "lost"), do: {:error, "lost names 999, no one change here"}
    def lane_changes(_root, _name), do: {:ok, []}
  end

  @tag subject: "coding-loop/FR-403/lane-new-claims-the-queued-changes"
  test "a lane claims each change its queue row names, and none when one is taken", ctx do
    mirror!(ctx)
    put(ctx.main, ".gatehouse.exs", "[extensions: [#{inspect(QueueSection)}]]")
    holder = &IdClaims.holder(ctx.main, "server", &1, "refs/claims/")
    new = &LaneNew.create(ctx.main, &1, base: "local", dir: ctx.wt, env: ctx.env)

    assert {:error, msg} = new.("lost")
    assert msg =~ "names 999, no one change here; nothing created"

    :ok = IdClaims.claim(ctx.main, "server", "255-gates", "lane/other", "refs/claims/")
    assert {:error, msg} = new.("rsspeed")
    assert msg =~ "255-gates is claimed by lane/other"
    assert holder.("263-speed") == nil
    refute File.exists?(ctx.wt)

    IdClaims.release(ctx.main, "server", "255-gates", "refs/claims/")
    assert {:ok, _} = new.("rsspeed")
    assert holder.("263-speed") =~ "lane/rsspeed"
    assert holder.("255-gates") =~ "lane/rsspeed"
  end

  defp mirror!(ctx) do
    mirror = Path.join(ctx.tmp_dir, "mirror.git")
    {_, 0} = System.cmd("git", ["init", "-q", "--bare", "-b", "main", mirror])
    git!(ctx.main, ["remote", "add", "server", mirror])
    git!(ctx.main, ["push", "-q", "server", "main"])
    git!(ctx.main, ["fetch", "-q", "server"])

    elsewhere = Path.join(ctx.tmp_dir, "elsewhere")
    {_, 0} = System.cmd("git", ["clone", "-q", mirror, elsewhere])
    git(elsewhere, ~w(config user.email t@example.com))
    git(elsewhere, ~w(config user.name t))
    put(elsewhere, "landed.txt", "landed")
    commit(elsewhere, "landed")
    git!(elsewhere, ["push", "-q", "origin", "main"])

    {tip, 0} = System.cmd("git", ["-C", elsewhere, "rev-parse", "HEAD"])
    String.trim(tip)
  end

  defp head(dir) do
    {sha, 0} = System.cmd("git", ["-C", dir, "rev-parse", "HEAD"])
    String.trim(sha)
  end

  test "a lane on the mirror's branch starts at the fetched tip, ahead of the local one", ctx do
    tip = mirror!(ctx)
    refute head(ctx.main) == tip

    assert {:ok, path} =
             LaneNew.create(ctx.main, "one", base: "server/main", dir: ctx.wt, env: ctx.env)

    assert head(path) == tip
  end

  test "a continuation starts at its predecessor's pushed tip until the base holds it", ctx do
    mirror!(ctx)
    git!(ctx.main, ["switch", "-q", "-c", "lane/pred"])
    put(ctx.main, "pred.txt", "pred")
    commit(ctx.main, "pred")
    git!(ctx.main, ["push", "-q", "server", "lane/pred"])
    pred = head(ctx.main)
    git!(ctx.main, ["switch", "-q", "main"])

    opts = [base: "server/main", after: "pred", env: ctx.env]
    assert {:ok, path} = LaneNew.create(ctx.main, "one", [dir: ctx.wt] ++ opts)
    assert head(path) == pred

    git!(ctx.main, ["fetch", "-q", "server", "main"])
    git!(ctx.main, ["merge", "-q", "--no-edit", "server/main"])
    git!(ctx.main, ["merge", "-q", "--no-edit", "lane/pred"])
    git!(ctx.main, ["push", "-q", "server", "HEAD:main"])
    two = Path.join(ctx.tmp_dir, "wt/two")
    assert {:ok, path} = LaneNew.create(ctx.main, "two", [dir: two] ++ opts)
    assert head(path) == head(ctx.main)
  end

  test "an unreachable mirror creates nothing and names the fix", ctx do
    git!(ctx.main, ["remote", "add", "server", Path.join(ctx.tmp_dir, "gone.git")])

    assert {:error, msg} =
             LaneNew.create(ctx.main, "one", base: "server/main", dir: ctx.wt, env: ctx.env)

    assert msg =~ "could not fetch main from server"
    assert msg =~ "--base local"
    refute File.exists?(ctx.wt)
  end

  test "a local-only base is refused and local starts from the checkout's HEAD", ctx do
    mirror!(ctx)
    git!(ctx.main, ["switch", "-q", "-c", "mine"])
    put(ctx.main, "mine.txt", "mine")
    commit(ctx.main, "mine")

    assert {:error, msg} =
             LaneNew.create(ctx.main, "one", base: "mine", dir: ctx.wt, env: ctx.env)

    assert msg =~ "mine is a commit no remote holds"
    assert msg =~ "--base local"
    refute File.exists?(ctx.wt)

    assert {:ok, _} = LaneNew.create(ctx.main, "one", base: "main", dir: ctx.wt, env: ctx.env)

    two = Path.join(ctx.tmp_dir, "wt/two")
    assert {:ok, path} = LaneNew.create(ctx.main, "two", base: "local", dir: two, env: ctx.env)
    assert head(path) == head(ctx.main)
  end

  defp git_dir(dir) do
    {out, 0} = System.cmd("git", ["-C", dir, "rev-parse", "--path-format=absolute", "--git-dir"])
    String.trim(out)
  end

  @tag scenario: "verification/FR-1300/S4"
  test "verification/FR-1300/S4 a lane is created on a kit checkout", ctx do
    kit = Path.join(ctx.tmp_dir, "kit")
    File.mkdir_p!(kit)
    relative = Path.join(ctx.main, "../kit")

    assert {:ok, path} =
             LaneNew.create(ctx.main, "one",
               base: "main",
               dir: ctx.wt,
               env: ctx.env,
               kit: relative
             )

    assert File.read!(Path.join(git_dir(path), "lagrange-path")) == kit <> "\n"
    refute File.exists?(Path.join(git_dir(ctx.main), "lagrange-path"))
    assert {"", 0} = System.cmd("git", ["-C", path, "status", "--porcelain"])
  end

  @tag scenario: "verification/FR-1300/S5"
  test "verification/FR-1300/S5 a missing kit refuses the lane", ctx do
    missing = Path.join(ctx.tmp_dir, "no/such/dir")

    assert {:error, msg} =
             LaneNew.create(ctx.main, "one",
               base: "main",
               dir: ctx.wt,
               env: ctx.env,
               kit: missing
             )

    assert msg =~ missing
    refute File.exists?(ctx.wt)
    assert {"", 0} = System.cmd("git", ["-C", ctx.main, "branch", "--list", "lane/one"])
    refute File.exists?(ctx.log)
  end

  # The task runs on this repository's root, so each call carries a name
  # the lane check refuses: a broken option can never create a lane here.
  test "the task passes --kit through and refuses an unknown option", ctx do
    missing = Path.join(ctx.tmp_dir, "no/such/dir")

    assert_raise Mix.Error, ~r/unknown option --kitt/, fn ->
      Mix.Tasks.Gatehouse.Lane.New.run(["not a name", "--kitt", missing])
    end

    assert_raise Mix.Error, ~r/#{Regex.escape(missing)}/, fn ->
      Mix.Tasks.Gatehouse.Lane.New.run(["not a name", "--kit", missing])
    end
  end
end
