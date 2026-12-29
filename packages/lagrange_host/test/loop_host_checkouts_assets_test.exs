# protects: a row with assets gets npm ci and the pinned browser in its clone as the account, once per lock file or profile and again after a failed one without failing the converge (deployment/FR-358)
defmodule LagrangeHost.LoopHostCheckoutsAssetsTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  import LagrangeHost.LoopHostCase
  import LagrangeHost.LoopHostCheckoutsCase

  @accounts %{"name" => "dev1", "lanes" => 3, "slots" => 4, "plan" => "max_5x"}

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
      assert calls(dir, "npm ci") == []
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
end
