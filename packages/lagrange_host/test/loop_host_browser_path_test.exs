# protects: lagrange-browser links the pinned full chromium as chromium in the account's ~/.local/bin and runs it, names a pinned binary that does not run `--version` with `failed:` and exit 1, and the role runs it for each pool user that runs turns, as that user, so the user's own cache holds the pinned browsers and its chromium runs (deployment/FR-424/S1 to S3)
defmodule LagrangeHost.LoopHostBrowserPathTest do
  use ExUnit.Case, async: true

  @moduletag :local_play

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  import LagrangeHost.LoopHostCase
  import LagrangeHost.LoopHostCheckoutsCase

  @script Path.join(LagrangeHost.package_roles(), "loop_host/files/lagrange-browser")

  @bins %{
    "npm" => ~S|#!/bin/sh
mkdir -p node_modules/playwright-core
printf '{\n  "browsers": [\n    {\n      "name": "chromium",\n      "revision": "1248"\n    },\n    {\n      "name": "chromium-headless-shell",\n      "revision": "1248"\n    }\n  ]\n}\n' > node_modules/playwright-core/browsers.json
|,
    "npx" => ~S|#!/bin/sh
case "$*" in *"--version") echo "Version 1.64.1" ;; esac
|,
    "ldd" => ~S|#!/bin/sh
echo "	libc.so.6 => /lib/libc.so.6"
|
  }

  # A seat with a lock file, the pinned revision in browsers.json and a complete cache whose chromium answers `--version`
  # with `version_exit`.
  defp fixture(dir, version_exit) do
    write_bins(dir, @bins)
    home = Path.join(dir, "acct")
    assets = Path.join(dir, "seat/assets")
    File.mkdir_p!(Path.join(assets, "node_modules/playwright-core"))
    File.write!(Path.join(assets, "package-lock.json"), "{}\n")

    File.write!(
      Path.join(assets, "node_modules/playwright-core/browsers.json"),
      ~s({"browsers": [\n {\n  "name": "chromium",\n  "revision": "1248"\n },\n {\n  "name": "chromium-headless-shell",\n  "revision": "1248"\n }\n]}\n)
    )

    cache = Path.join(home, ".cache/ms-playwright")

    for {d, bin} <- [
          {"chromium-1248", "chrome"},
          {"chromium_headless_shell-1248", "headless_shell"}
        ] do
      File.mkdir_p!(Path.join(cache, "#{d}/chrome-linux"))
      File.touch!(Path.join(cache, "#{d}/INSTALLATION_COMPLETE"))
      path = Path.join(cache, "#{d}/chrome-linux/#{bin}")
      File.write!(path, "#!/bin/sh\necho Chromium 1.0\nexit #{version_exit}\n")
      File.chmod!(path, 0o755)
    end

    %{home: home, assets: assets, state: Path.join(home, ".local/state/lagrange"), cache: cache}
  end

  defp run(dir, f) do
    System.cmd(@script, [f.assets, f.state, "seat", f.home],
      env: [{"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}],
      stderr_to_stdout: true
    )
  end

  describe "deployment/FR-424/S1" do
    @describetag scenario: "deployment/FR-424/S1"

    # guards: a prepush that asked for `chromium` on PATH and found none (2026-11-17, dev1: the cache held the pinned
    # browser and no command named chromium)
    test "the pinned chromium is linked as chromium in the account's .local/bin and runs", %{
      tmp_dir: dir
    } do
      f = fixture(dir, 0)
      link = Path.join(f.home, ".local/bin/chromium")

      assert {out, 0} = run(dir, f)
      assert {:ok, target} = File.read_link(link), out
      assert target == Path.join(f.cache, "chromium-1248/chrome-linux/chrome")
      assert {_, 0} = System.cmd(link, ["--version"])

      assert {out, 0} = run(dir, f)
      assert File.read_link!(link) == target, out
    end
  end

  describe "deployment/FR-424/S2" do
    @describetag scenario: "deployment/FR-424/S2"

    test "a pinned chromium that does not run is named and ends 1", %{tmp_dir: dir} do
      f = fixture(dir, 3)
      binary = Path.join(f.cache, "chromium-1248/chrome-linux/chrome")

      assert {out, 1} = run(dir, f)
      assert out =~ ~r/^failed: .*#{Regex.escape(binary)}/m, out
    end
  end

  describe "deployment/FR-424/S3" do
    @describetag scenario: "deployment/FR-424/S3"

    @assets_rows [%{"name" => "demo", "branch" => "develop", "assets" => "assets"}]
    @claude [%{"name" => "dev1"}, %{"name" => "pool", "user" => "pool"}]

    test "a pool user with no cache gets the pinned browsers and a chromium of its own", %{
      tmp_dir: dir
    } do
      mirror = seed_mirror(dir)
      File.mkdir_p!(Path.join(dir, "work/assets"))
      advance_mirror(dir, mirror, "assets/package-lock.json")
      File.mkdir_p!(home(dir, "pool"))

      {out, 0} =
        converge(dir, %{"name" => "dev1"}, repos: @assets_rows, claude: @claude)

      cache = Path.join(home(dir, "pool"), ".cache/ms-playwright")
      assert File.regular?(Path.join(cache, "chromium-1248/INSTALLATION_COMPLETE")), out
      link = Path.join(home(dir, "pool"), ".local/bin/chromium")
      assert {_, 0} = System.cmd(link, ["--version"])
      assert File.exists?(Path.join(home(dir, "dev1"), ".local/bin/chromium")), out

      # The second converge only shares the node_modules the first one made; the third changes nothing, the pool
      # user's browser tier included.
      {_, 0} = converge(dir, %{"name" => "dev1"}, repos: @assets_rows, claude: @claude)
      {out, 0} = converge(dir, %{"name" => "dev1"}, repos: @assets_rows, claude: @claude)
      assert out =~ "changed=0", out
    end
  end
end
