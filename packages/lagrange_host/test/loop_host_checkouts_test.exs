# protects: a loop account's clone is made from the mirror, a clean one is detached at the mirror's row branch with every local branch kept, a dirty one is kept and named, a foreign origin is kept and named, the host profile is written from the row and restored, a leftover ~/.profile.loop is noticed and untouched, and the setup runs once per lock file or profile and again after a failed one without failing the converge (deployment/FR-250/S2, S4, deployment/FR-253/S1 to S4, S6 to S8, deployment/FR-247/S1 idempotence, a commit only a detached HEAD holds is kept under refs/kept/ and named, deployment/FR-523/S1 to S3, and each checkout has a server remote at its mirror, verification/FR-1158/S6)
defmodule LagrangeHost.LoopHostCheckoutsTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  import LagrangeHost.LoopHostCase
  import LagrangeHost.LoopHostCheckoutsCase

  @accounts %{"name" => "dev1", "lanes" => 3, "slots" => 4, "plan" => "max_5x"}

  describe "deployment/FR-250/S4" do
    @describetag scenario: "deployment/FR-250/S4"

    test "the profile is written from the row, a hand edit is restored, and the old file is only noticed",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      File.mkdir_p!(home(dir, "dev1"))
      old = Path.join(home(dir, "dev1"), ".profile.loop")
      File.write!(old, "export LAGRANGE_LOOP_DATABASE_URL=x\n")

      {out, 0} = converge(dir, @accounts)

      assert {terms, _} = Code.eval_file(profile(dir, "dev1"))

      assert terms[:database] ==
               "ecto://dev1@localhost/lagrange_loop_dev1?socket_dir=/var/run/postgresql"

      assert terms[:lanes] == 3
      assert terms[:slots] == 4
      assert terms[:service] == :systemd
      assert terms[:plan] == :max_5x
      {uid, 0} = System.cmd("id", ["-u"])
      assert terms[:docker_host] == "unix:///run/user/#{String.trim(uid)}/docker.sock"
      assert out =~ "superseded", out
      assert File.read!(old) == "export LAGRANGE_LOOP_DATABASE_URL=x\n"
      assert setups(dir) == 1

      File.write!(profile(dir, "dev1"), "[database: \"ecto://x@localhost/other\"]\n")
      {out, 0} = converge(dir, @accounts)

      assert {terms, _} = Code.eval_file(profile(dir, "dev1"))
      assert terms[:database] =~ "lagrange_loop_dev1", out
      assert setups(dir) == 2, out
    end
  end

  describe "deployment/FR-250/S2" do
    @describetag scenario: "deployment/FR-250/S2"

    test "an existing checkout keeps its commit and its uncommitted file", %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      File.mkdir_p!(Path.dirname(clone(dir, "dev1")))
      git(~w(clone --branch develop #{mirror} #{clone(dir, "dev1")}))
      git(~w(commit --allow-empty -m mine), cd: clone(dir, "dev1"))
      File.write!(Path.join(clone(dir, "dev1"), "mix.lock"), "%{mine: 1}\n")
      head = git(~w(rev-parse HEAD), cd: clone(dir, "dev1"))

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: clone(dir, "dev1")) == head, out
      assert File.read!(Path.join(clone(dir, "dev1"), "mix.lock")) == "%{mine: 1}\n"
    end

    test "a foreign origin is kept and both URLs are named", %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      File.mkdir_p!(Path.dirname(clone(dir, "dev1")))
      git(~w(clone --branch develop #{mirror} #{clone(dir, "dev1")}))
      git(~w(remote set-url origin https://example.invalid/demo.git), cd: clone(dir, "dev1"))

      {out, 0} = converge(dir, @accounts)

      assert git(~w(remote get-url origin), cd: clone(dir, "dev1")) ==
               "https://example.invalid/demo.git"

      assert out =~ "https://example.invalid/demo.git", out
      assert out =~ mirror, out
    end
  end

  describe "verification/FR-1158/S6" do
    @describetag scenario: "verification/FR-1158/S6"

    test "a checkout gets a server remote at its mirror, a wrong one is re-pointed, and a second converge changes nothing",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)

      {out, 0} = converge(dir, @accounts)
      assert git(~w(remote get-url server), cd: clone(dir, "dev1")) == mirror, out

      git(~w(remote set-url server /elsewhere.git), cd: clone(dir, "dev1"))
      {out, 0} = converge(dir, @accounts)
      assert git(~w(remote get-url server), cd: clone(dir, "dev1")) == mirror, out

      {out, 0} = converge(dir, @accounts)
      assert out =~ "changed=0", out
      assert git(~w(remote get-url origin), cd: clone(dir, "dev1")) == mirror
    end
  end

  describe "deployment/FR-358" do
    @describetag scenario: "deployment/FR-358"

    @assets_rows [%{"name" => "demo", "branch" => "develop", "assets" => "assets"}]

    defp with_assets(dir) do
      mirror = seed_mirror(dir)
      File.mkdir_p!(Path.join(dir, "work/assets"))
      advance_mirror(dir, mirror, "assets/package-lock.json")
      mirror
    end

    defp log_lines(dir),
      do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

    defp calls(dir, prefix),
      do: Enum.filter(log_lines(dir), &String.starts_with?(&1, prefix))

    @tag scenario: "deployment/FR-358/S1"
    test "S1: a row with assets gets npm ci and the pinned browser in the clone, as the account",
         %{tmp_dir: dir} do
      with_assets(dir)

      {out, 0} = converge(dir, @accounts, repos: @assets_rows)

      assets = Path.join(clone(dir, "dev1"), "assets")
      assert ["npm ci in " <> ^assets] = calls(dir, "npm ci"), out
      assert [line] = calls(dir, "npx playwright install")
      assert line == "npx playwright install chromium chromium-headless-shell in #{assets}"

      # SCR-002: the full chromium too, the directory a product's preflight at an older gatehouse pin asks for.
      for name <- ["chromium_headless_shell-1248", "chromium-1248"] do
        browser = Path.join(home(dir, "dev1"), ".cache/ms-playwright/#{name}")
        assert File.regular?(Path.join(browser, "INSTALLATION_COMPLETE")), "#{name}\n#{out}"
      end

      assert Enum.any?(
               File.ls!(Path.join(home(dir, "dev1"), ".local/state/lagrange")),
               &(&1 =~ "browser")
             )
    end

    @tag scenario: "deployment/FR-358/S2"
    test "S2: a second converge runs neither command, and a moved lock file runs npm ci again",
         %{tmp_dir: dir} do
      mirror = with_assets(dir)
      {_, 0} = converge(dir, @accounts, repos: @assets_rows)

      {out, 0} = converge(dir, @accounts, repos: @assets_rows)
      assert out =~ "changed=0", out
      assert length(calls(dir, "npm ci")) == 1
      assert length(calls(dir, "npx playwright install")) == 1

      File.write!(Path.join(dir, "work/assets/package-lock.json"), "{\"v\":2}\n")
      work = Path.join(dir, "work")
      git(~w(add assets), cd: work)
      git(~w(commit -m lock2), cd: work)
      git(~w(push #{mirror} develop), cd: work)
      {out, 0} = converge(dir, @accounts, repos: @assets_rows)
      assert length(calls(dir, "npm ci")) == 2, out
      assert length(calls(dir, "npx playwright install")) == 1
    end

    @tag scenario: "deployment/FR-358/S3"
    test "S3: a failed npm ci is named, leaves no stamp, passes, and runs again next converge",
         %{tmp_dir: dir} do
      with_assets(dir)

      {out, 0} = converge(dir, @accounts, repos: @assets_rows, npm_fails: true)
      assert out =~ "warning", out
      assert out =~ "npm ERR! boom", out
      assert calls(dir, "npx playwright install") == []

      # The failed `npm ci` left node_modules behind, so only the missing stamp makes the next converge run it again.
      state = Path.join(home(dir, "dev1"), ".local/state/lagrange")
      assert File.dir?(Path.join([clone(dir, "dev1"), "assets", "node_modules"]))
      refute Enum.any?(File.ls!(state), &(&1 =~ "browser_npm")), inspect(File.ls!(state))

      {out, 0} = converge(dir, @accounts, repos: @assets_rows)
      assert length(calls(dir, "npm ci")) == 2, out
      assert length(calls(dir, "npx playwright install")) == 1
    end

    @tag scenario: "deployment/FR-358/S4"
    test "S4: a row without assets gets neither command, a bad assets value is refused naming the row",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      {_, 0} = converge(dir, @accounts)
      assert calls(dir, "npm") == []
      assert calls(dir, "npx") == []

      for bad <- ["../x", "/etc", "", 1, nil, "a/../b"] do
        assert {:error, message} =
                 LagrangeHost.LoopRows.check(
                   %{"name" => "dev1"},
                   nil,
                   [%{"name" => "resher", "assets" => bad}],
                   [],
                   "loop.yml"
                 )

        assert message =~ "resher" and message =~ "assets"
      end

      assert {:ok, _} =
               LagrangeHost.LoopRows.check(
                 %{"name" => "dev1"},
                 nil,
                 [%{"name" => "resher", "assets" => "assets"}],
                 [],
                 "loop.yml"
               )
    end

    @tag scenario: "deployment/FR-358/S5"
    test "S5: an unresolved library is named and no package is installed", %{tmp_dir: dir} do
      with_assets(dir)

      {out, 0} = converge(dir, @accounts, repos: @assets_rows, ldd_missing: true)
      assert out =~ "libnss3.so", out
      assert out =~ "warning", out
      assert calls(dir, "apt") == []
    end

    @tag scenario: "deployment/FR-358/S1"
    test "S1: the helper a prepush seat runs prepares a clone that kept its node_modules across a clean",
         %{tmp_dir: dir} do
      with_assets(dir)
      {_, 0} = converge(dir, @accounts, repos: @assets_rows)
      seat = Path.join(dir, "seat")
      File.mkdir_p!(Path.join(seat, "assets"))
      File.write!(Path.join(seat, "assets/package-lock.json"), "{}\n")
      state = Path.join(home(dir, "dev1"), ".local/state/lagrange")

      run = fn ->
        System.cmd(
          Path.join(dir, "bin/lagrange-browser"),
          [Path.join(seat, "assets"), state, "seat", home(dir, "dev1")],
          env: [
            {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")},
            {"STUB_LOG", Path.join(dir, "log")},
            {"STUB_LDD_MISSING", Path.join(dir, "none")}
          ],
          stderr_to_stdout: true
        )
      end

      assert {out, 0} = run.()
      assert out =~ "changed: npm", out
      assert {out, 0} = run.()
      refute out =~ "changed:", out
      File.rm_rf!(Path.join(seat, "assets/node_modules"))
      assert {out, 0} = run.()
      assert out =~ "changed: npm", out
    end

    # guards: a pinned browser pruned from the cache while the version stamp still names it (2026-11-16, dev1: the
    # cache held only chromium_headless_shell-1248 and every RESHER prepush stopped at exit 75 asking for chromium-1248).
    @tag scenario: "deployment/FR-358/S2"
    @tag subject: "LagrangeHost/browser-tier-reinstalls-a-pruned-browser"
    test "S2: a pinned browser gone from the cache is installed again, an incomplete install is named and leaves no stamp",
         %{tmp_dir: dir} do
      with_assets(dir)
      {_, 0} = converge(dir, @accounts, repos: @assets_rows)
      assets = Path.join(clone(dir, "dev1"), "assets")
      cache = Path.join(home(dir, "dev1"), ".cache/ms-playwright")
      state = Path.join(home(dir, "dev1"), ".local/state/lagrange")

      run = fn env ->
        System.cmd(
          Path.join(dir, "bin/lagrange-browser"),
          [assets, state, "demo", home(dir, "dev1")],
          env:
            [
              {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")},
              {"STUB_LOG", Path.join(dir, "log")},
              {"STUB_LDD_MISSING", Path.join(dir, "none")}
            ] ++ env,
          stderr_to_stdout: true
        )
      end

      assert {out, 0} = run.([])
      refute out =~ "changed:", out

      File.rm_rf!(Path.join(cache, "chromium-1248"))
      assert {out, 0} = run.([])
      assert out =~ "changed: browser", out
      assert File.regular?(Path.join(cache, "chromium-1248/INSTALLATION_COMPLETE")), out
      assert length(calls(dir, "npx playwright install")) == 2

      File.rm!(Path.join(cache, "chromium-1248/INSTALLATION_COMPLETE"))
      File.rm!(Path.join(state, "browser_pw.demo"))
      partial = Path.join(dir, "partial")
      File.write!(partial, "")
      assert {out, 1} = run.([{"STUB_NPX_PARTIAL", partial}])
      assert out =~ "failed: playwright install in #{assets} left #{cache}/chromium-1248", out
      refute File.exists?(Path.join(state, "browser_pw.demo"))
    end
  end

  defp detached?(path) do
    {_, status} = System.cmd("git", ~w(symbolic-ref -q HEAD), cd: path)
    status != 0
  end

  describe "deployment/FR-253/S1" do
    @describetag scenario: "deployment/FR-253/S1"

    test "a clean checkout behind the mirror is detached at the branch of the mirror and a second converge changes nothing",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      advance_mirror(dir, mirror, "second.txt")
      want = git(~w(rev-parse develop), cd: mirror)
      path = clone(dir, "dev1")

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: path) == want, out
      assert detached?(path), out
      assert File.exists?(Path.join(path, "second.txt"))
      refute out =~ "warning:", out
      assert setups(dir) == 1

      {out, 0} = converge(dir, @accounts)
      assert out =~ "changed=0", out
    end

    test "a checkout already detached at the mirror is left and a second converge changes nothing",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      path = clone(dir, "dev1")
      {_, 0} = converge(dir, @accounts)
      want = git(~w(rev-parse develop), cd: mirror)

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: path) == want, out
      assert detached?(path), out
      assert out =~ "changed=0", out
      refute out =~ "warning:", out
    end
  end

  describe "deployment/FR-253/S2" do
    @describetag scenario: "deployment/FR-253/S2"

    setup %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      advance_mirror(dir, mirror, "second.txt")
      %{mirror: mirror, path: clone(dir, "dev1")}
    end

    test "a modified tracked file keeps the checkout and is named", %{tmp_dir: dir, path: path} do
      File.write!(Path.join(path, "mix.lock"), "%{mine: 1}\n")
      head = git(~w(rev-parse HEAD), cd: path)

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: path) == head, out
      assert git(~w(rev-parse --abbrev-ref HEAD), cd: path) == "develop", out
      assert File.read!(Path.join(path, "mix.lock")) == "%{mine: 1}\n"

      assert out =~
               ~r/warning: dev1's checkout #{Regex.escape(path)} stays where it is;[^"]*dirty/s,
             out
    end

    test "a modified tracked file on another branch keeps the checkout and is named",
         %{tmp_dir: dir, path: path} do
      git(~w(checkout -b topic), cd: path)
      File.write!(Path.join(path, "mix.lock"), "%{mine: 1}\n")
      head = git(~w(rev-parse HEAD), cd: path)

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: path) == head, out
      assert git(~w(rev-parse --abbrev-ref HEAD), cd: path) == "topic", out
      assert File.read!(Path.join(path, "mix.lock")) == "%{mine: 1}\n"
      assert out =~ ~r/warning: dev1's checkout \S+ stays where it is;[^"]*dirty/s, out
    end
  end

  describe "deployment/FR-253/S6" do
    @describetag scenario: "deployment/FR-253/S6"

    setup %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      advance_mirror(dir, mirror, "second.txt")
      %{path: clone(dir, "dev1"), want: git(~w(rev-parse develop), cd: mirror)}
    end

    test "a clean checkout on a topic with a commit the mirror lacks is detached at the branch of the mirror",
         %{tmp_dir: dir, path: path, want: want} do
      git(~w(checkout -b topic), cd: path)
      git(~w(commit --allow-empty -m mine), cd: path)
      File.write!(Path.join(path, "scratch.txt"), "mine\n")
      topic = git(~w(rev-parse topic), cd: path)
      develop = git(~w(rev-parse develop), cd: path)

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: path) == want, out
      assert detached?(path), out
      assert git(~w(rev-parse topic), cd: path) == topic
      assert git(~w(rev-parse develop), cd: path) == develop
      assert File.read!(Path.join(path, "scratch.txt")) == "mine\n"
      refute out =~ "warning:", out

      {out, 0} = converge(dir, @accounts)
      assert out =~ "changed=0", out
    end

    test "a clean checkout on a local branch ahead of the mirror is detached at the branch of the mirror",
         %{tmp_dir: dir, path: path, want: want} do
      git(~w(pull --ff-only), cd: path)
      git(~w(commit --allow-empty -m mine), cd: path)
      ahead = git(~w(rev-parse develop), cd: path)

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: path) == want, out
      assert detached?(path), out
      assert git(~w(rev-parse develop), cd: path) == ahead
      refute out =~ "warning:", out

      {out, 0} = converge(dir, @accounts)
      assert out =~ "changed=0", out
    end
  end

  describe "deployment/FR-253/S7" do
    @describetag scenario: "deployment/FR-253/S7"

    test "a check run leaves a clean checkout on another branch where it is", %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      advance_mirror(dir, mirror, "second.txt")
      path = clone(dir, "dev1")
      git(~w(checkout -b topic), cd: path)
      head = git(~w(rev-parse HEAD), cd: path)

      {out, 0} = converge(dir, @accounts, check: true)

      assert git(~w(rev-parse --abbrev-ref HEAD), cd: path) == "topic", out
      assert git(~w(rev-parse HEAD), cd: path) == head, out
    end
  end

  describe "deployment/FR-253/S8" do
    @describetag scenario: "deployment/FR-253/S8"

    test "a diverged checkout is detached at the branch of the mirror whether or not the mirror holds its commit by patch",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      path = clone(dir, "dev1")
      File.write!(Path.join(path, "local.txt"), "new\n")
      git(~w(add local.txt), cd: path)
      git(~w(commit -m priority), cd: path)
      local = git(~w(rev-parse develop), cd: path)
      advance_mirror(dir, mirror, "local.txt")
      advance_mirror(dir, mirror, "second.txt")
      want = git(~w(rev-parse develop), cd: mirror)

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: path) == want, out
      assert detached?(path), out
      assert git(~w(rev-parse develop), cd: path) == local
      refute out =~ "warning:", out
      assert setups(dir) == 1

      git(~w(checkout develop), cd: path)
      File.write!(Path.join(path, "other.txt"), "mine\n")
      git(~w(add other.txt), cd: path)
      git(~w(commit -m other), cd: path)
      local = git(~w(rev-parse develop), cd: path)
      advance_mirror(dir, mirror, "mix.lock")
      want = git(~w(rev-parse develop), cd: mirror)

      {out, 0} = converge(dir, @accounts)

      assert git(~w(rev-parse HEAD), cd: path) == want, out
      assert detached?(path), out
      assert git(~w(rev-parse develop), cd: path) == local
      refute out =~ "warning:", out
      assert setups(dir) == 2

      {out, 0} = converge(dir, @accounts)
      assert out =~ "changed=0", out
    end
  end

  describe "deployment/FR-253/S3" do
    @describetag scenario: "deployment/FR-253/S3"

    test "a check run leaves a checkout behind the mirror where it is", %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      advance_mirror(dir, mirror, "second.txt")
      head = git(~w(rev-parse HEAD), cd: clone(dir, "dev1"))

      {out, 0} = converge(dir, @accounts, check: true)

      assert git(~w(rev-parse HEAD), cd: clone(dir, "dev1")) == head, out
      assert git(~w(rev-parse refs/remotes/origin/develop), cd: clone(dir, "dev1")) == head
    end
  end

  describe "deployment/FR-523" do
    setup %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      seed_clone(dir, mirror)
      advance_mirror(dir, mirror, "second.txt")
      path = clone(dir, "dev1")
      git(~w(checkout -q --detach), cd: path)
      git(["commit", "--allow-empty", "-q", "-m", "approve c1"], cd: path)
      %{path: path, want: git(~w(rev-parse develop), cd: mirror)}
    end

    defp kept(path), do: git(["for-each-ref", "--format=%(refname)", "refs/kept"], cd: path)

    @tag scenario: "deployment/FR-523/S1"
    test "a detached-only commit is kept and named", %{tmp_dir: dir, path: path, want: want} do
      commit = git(~w(rev-parse HEAD), cd: path)
      sha12 = String.slice(commit, 0, 12)

      {out, 0} = converge(dir, @accounts)

      assert git(["rev-parse", "refs/kept/" <> sha12], cd: path) == commit, out
      assert git(~w(rev-parse HEAD), cd: path) == want, out
      assert detached?(path), out
      refute git(["for-each-ref", "--format=%(refname)", "refs/heads"], cd: path) =~ "kept"

      assert out =~
               ~r/warning: dev1's checkout #{Regex.escape(path)} held commit #{sha12} \(approve c1\) on a detached HEAD only;\s+kept as refs\/kept\/#{sha12}/s,
             out

      {out, 0} = converge(dir, @accounts)
      refute out =~ "warning:", out
      assert kept(path) == "refs/kept/" <> sha12
    end

    @tag scenario: "deployment/FR-523/S2"
    test "a commit a ref holds writes nothing", %{tmp_dir: dir, path: path} do
      commit = git(~w(rev-parse HEAD), cd: path)
      git(["branch", "approve/1a2b3c4d", commit], cd: path)

      {out, 0} = converge(dir, @accounts)

      assert kept(path) == "", out
      assert git(~w(rev-parse approve/1a2b3c4d), cd: path) == commit
      refute out =~ "warning:", out
    end

    @tag scenario: "deployment/FR-523/S3"
    test "check mode keeps nothing", %{tmp_dir: dir, path: path} do
      head = git(~w(rev-parse HEAD), cd: path)

      {out, 0} = converge(dir, @accounts, check: true)

      assert kept(path) == "", out
      assert git(~w(rev-parse HEAD), cd: path) == head, out
    end
  end

  describe "deployment/FR-253/S4" do
    @describetag scenario: "deployment/FR-253/S4"

    test "a setup that fails is named, writes no stamp and is run again by the next converge",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      stamp = Path.join(home(dir, "dev1"), ".local/state/lagrange/loop_setup.demo")

      {out, 0} = converge(dir, @accounts, mix_fails: true)

      assert out =~ ~r/warning: the setup of dev1's demo failed[^"]*setup refused: boom/s, out
      assert setups(dir) == 1
      refute File.exists?(stamp)

      {out, 0} = converge(dir, @accounts)
      assert setups(dir) == 2, out
      assert File.exists?(stamp)
      refute out =~ "warning:", out
    end
  end

  describe "deployment/FR-247/S1" do
    @describetag scenario: "deployment/FR-247/S1"

    test "a missing checkout is cloned, set up once, and a second converge changes nothing",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)

      {out, 0} = converge(dir, @accounts)
      assert File.exists?(Path.join(clone(dir, "dev1"), "mix.lock")), out

      assert git(~w(rev-parse HEAD), cd: clone(dir, "dev1")) ==
               git(~w(rev-parse develop), cd: mirror)

      assert setups(dir) == 1

      {out, 0} = converge(dir, @accounts)
      assert out =~ "changed=0", out
      assert setups(dir) == 1
    end
  end

  describe "testing/FR-1190/S3" do
    @describetag scenario: "testing/FR-1190/S3"

    test "a checkout runs the hooks gatehouse ships, and a repository keeps its own",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)
      work = Path.join(dir, "work")
      hook = Path.join(work, "packages/gatehouse/priv/githooks/pre-push")
      File.mkdir_p!(Path.dirname(hook))
      File.write!(hook, "#!/bin/sh\n")
      git(~w(add packages), cd: work)
      git(~w(commit -m hooks), cd: work)
      git(~w(push #{mirror} develop), cd: work)
      seed_clone(dir, mirror)
      git(~w(config core.hooksPath .githooks), cd: clone(dir, "dev1"))

      {out, 0} = converge(dir, @accounts)

      assert git(~w(config core.hooksPath), cd: clone(dir, "dev1")) ==
               "packages/gatehouse/priv/githooks",
             out

      {out, 0} = converge(dir, @accounts)
      assert out =~ "changed=0", out

      File.mkdir_p!(Path.join(clone(dir, "dev1"), "own"))
      git(~w(config core.hooksPath own), cd: clone(dir, "dev1"))
      {out, 0} = converge(dir, @accounts)
      assert git(~w(config core.hooksPath), cd: clone(dir, "dev1")) == "own", out
    end
  end
end
