defmodule Gatehouse.GatePreflightTest do
  @moduledoc """
  `testing/FR-1236`: a prepush checks its inputs in seconds and starts no step
  when one is missing.
  """
  # protects: a gate that fails after a long run on an input a check of seconds
  # would have named (a lock newer than node_modules, a missing browser, a
  # database that is down).
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, Gates, GitFixture, Preflight}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @gib 1024 * 1024 * 1024

  defmodule Gate do
    @moduledoc false
    def steps(_gate) do
      [
        %Gatehouse.Step{
          name: "marker",
          run: fn _ ->
            File.write!(Path.join(Gatehouse.Config.root(), "marker"), "")
            :ok
          end,
          fix: {:edit, "x"}
        }
      ]
    end
  end

  # The same step, run with the node_modules of `assets/`.
  defmodule BrowserGate do
    @moduledoc false
    def steps(gate), do: Enum.map(Gate.steps(gate), &%{&1 | npm: ["assets"]})
  end

  setup %{tmp_dir: dir} do
    port = Gatehouse.Ports.heavy_port()

    Config.put_scoped(:heavy_port, port)
    Config.put_scoped(:disk_floor_env, :unset)
    Config.put_scoped(:root, dir)
    Config.put_scoped(:docker_free_bytes, {:ok, 100 * @gib})

    {:ok, dir: dir, closed: port}
  end

  defp lock(packages) do
    JSON.encode!(%{
      "lockfileVersion" => 3,
      "packages" => Map.merge(%{"" => %{"name" => "assets"}}, packages)
    })
  end

  defp package(version), do: %{"version" => version, "integrity" => "sha512-#{version}"}

  # A checkout with `assets/` whose lock names `lock_packages` and whose
  # node_modules was installed from `installed`.
  defp assets!(dir, lock_packages, installed, extra \\ %{}) do
    files =
      Map.merge(
        %{
          "assets/package-lock.json" => lock(lock_packages),
          "assets/node_modules/.package-lock.json" => lock(installed),
          ".gitignore" => "node_modules/\n_build/\n",
          "a.txt" => "a\n"
        },
        extra
      )

    GitFixture.repo!(dir, files)
  end

  defp prepush(opts, gate \\ Gate), do: Gates.main(:prepush, [gates: gate], opts)
  defp ran?(dir), do: File.exists?(Path.join(dir, "marker"))

  @tag scenario: "testing/FR-1236/S1"
  test "a lock that moved after the install ends the prepush at 75 before any step", %{dir: dir} do
    assets!(dir, %{"node_modules/a" => package("2.0.0")}, %{"node_modules/a" => package("1.0.0")})

    assert catch_exit(prepush([free: 40 * @gib], BrowserGate)) == {:shutdown, 75}

    assert_received {:mix_shell, :error, [text]}
    assert text =~ "environment:"
    assert text =~ "assets/package-lock.json"
    assert text =~ "npm ci --prefix assets"
    refute ran?(dir)
  end

  @tag scenario: "testing/FR-1236/S1"
  test "a node_modules that is missing is named with the same repair", %{dir: dir} do
    GitFixture.repo!(dir, %{
      "assets/package-lock.json" => lock(%{"node_modules/a" => package("1.0.0")}),
      "a.txt" => "a\n"
    })

    assert {:gaps, [_head, line]} = Preflight.run(root: dir, free: 40 * @gib)
    assert line =~ "node_modules is missing"
    assert line =~ "npm ci --prefix assets"
  end

  @tag scenario: "testing/FR-1236/S1"
  test "a tracked lock whose node_modules is missing ends the prepush at 75 before any step", %{
    dir: dir
  } do
    GitFixture.repo!(dir, %{
      "assets/package-lock.json" => lock(%{"node_modules/a" => package("1.0.0")}),
      "a.txt" => "a\n"
    })

    assert catch_exit(prepush([free: 40 * @gib], BrowserGate)) == {:shutdown, 75}

    assert_received {:mix_shell, :error, [text]}
    assert text =~ "assets/node_modules is missing"
    assert text =~ "npm ci --prefix assets"
    refute ran?(dir)
  end

  @tag scenario: "testing/FR-1236/S1"
  test "a Playwright dependency with no tracked lock and no node_modules is a gap", %{dir: dir} do
    for dep <- ["playwright", "@playwright/test"] do
      File.rm_rf!(dir)
      File.mkdir_p!(dir)

      GitFixture.repo!(dir, %{
        "assets/package.json" => JSON.encode!(%{"devDependencies" => %{dep => "1.50.0"}}),
        "a.txt" => "a\n"
      })

      assert {:gaps, [_head, line]} = Preflight.run(root: dir, free: 40 * @gib)
      assert line =~ "assets/package.json depends on #{dep}"
      assert line =~ "no package-lock.json is tracked"
      assert line =~ "npm install --prefix assets"

      assert catch_exit(prepush([free: 40 * @gib], BrowserGate)) == {:shutdown, 75}
      assert_received {:mix_shell, :error, [text]}
      assert text =~ "assets/node_modules/#{dep} is missing"
      refute ran?(dir)
    end
  end

  @tag scenario: "testing/FR-1236/S4"
  test "a run with no step that uses the unlocked Playwright package starts without it", %{
    dir: dir
  } do
    GitFixture.repo!(dir, %{
      "assets/package.json" => JSON.encode!(%{"devDependencies" => %{"playwright" => "1.50.0"}}),
      "a.txt" => "a\n"
    })

    prepush(free: 40 * @gib)

    assert ran?(dir)
    refute_received {:mix_shell, :error, [_text]}
  end

  @tag scenario: "testing/FR-1236/S2"
  test "an unlocked Playwright dependency that is installed passes", %{dir: dir} do
    GitFixture.repo!(dir, %{
      "assets/package.json" => JSON.encode!(%{"dependencies" => %{"playwright" => "1.50.0"}}),
      "assets/node_modules/playwright/package.json" => "{}",
      ".gitignore" => "node_modules/\n",
      "a.txt" => "a\n"
    })

    assert {:ok, _line} = Preflight.run(root: dir, free: 40 * @gib)
  end

  @tag scenario: "testing/FR-1236/S1"
  test "mere existence of node_modules does not pass a lock that differs", %{dir: dir} do
    assets!(dir, %{"node_modules/a" => package("2.0.0")}, %{"node_modules/a" => package("1.0.0")})

    assert File.dir?(Path.join(dir, "assets/node_modules"))
    assert {:gaps, _lines} = Preflight.run(root: dir, free: 40 * @gib)
  end

  @tag scenario: "testing/FR-1236/S1"
  test "an optional package the lock names and this platform installed passes", %{dir: dir} do
    native = Map.put(package("1.0.0"), "optional", true)

    assets!(
      dir,
      %{"node_modules/a" => package("1.0.0"), "node_modules/a-darwin-arm64" => native},
      %{"node_modules/a" => package("1.0.0"), "node_modules/a-darwin-arm64" => native}
    )

    refute match?({:gaps, _}, Preflight.run(root: dir, free: 40 * @gib))
  end

  @tag scenario: "testing/FR-1236/S1"
  test "a package installed that the lock no longer names is a gap", %{dir: dir} do
    assets!(
      dir,
      %{"node_modules/a" => package("1.0.0")},
      %{"node_modules/a" => package("1.0.0"), "node_modules/gone" => package("1.0.0")}
    )

    assert {:gaps, _lines} = Preflight.run(root: dir, free: 40 * @gib)
  end

  @tag scenario: "testing/FR-1236/S1"
  test "a missing deps directory is named with mix deps.get", %{dir: dir} do
    GitFixture.repo!(dir, %{
      "mix.lock" =>
        ~s(%{\n  "jason": {:hex, :jason, "1.4.4", "x", [:mix], [], "hexpm", "y"},\n}\n),
      "a.txt" => "a\n"
    })

    assert {:gaps, [_head, line]} = Preflight.run(root: dir, free: 40 * @gib)
    assert line =~ "deps/ lacks 1 of 1 packages"
    assert line =~ "mix deps.get"
  end

  defp playwright!(dir, revision, shell_revision \\ nil) do
    File.mkdir_p!(Path.join(dir, "assets/node_modules/playwright-core"))

    File.write!(
      Path.join(dir, "assets/node_modules/playwright-core/browsers.json"),
      JSON.encode!(%{
        "browsers" =>
          [
            %{"name" => "chromium", "revision" => revision, "installByDefault" => true}
          ] ++ shell_entry(shell_revision)
      })
    )
  end

  defp shell_entry(nil), do: []

  defp shell_entry(revision),
    do: [
      %{"name" => "chromium-headless-shell", "revision" => revision, "installByDefault" => true}
    ]

  @tag scenario: "testing/FR-1236/S2"
  test "a browser revision absent from the cache is named with the install command", %{dir: dir} do
    assets!(dir, %{}, %{})
    playwright!(dir, "1148")
    cache = Path.join(dir, "cache")
    File.mkdir_p!(Path.join(cache, "chromium-1100"))

    assert {:gaps, [_head, line]} =
             Preflight.run(root: dir, free: 40 * @gib, browsers_path: cache)

    assert line =~ "chromium-1148"
    assert line =~ "playwright install chromium"
  end

  @tag scenario: "testing/FR-1236/S2"
  test "the revision in the cache passes", %{dir: dir} do
    assets!(dir, %{}, %{})
    playwright!(dir, "1148")
    cache = Path.join(dir, "cache")
    File.mkdir_p!(Path.join(cache, "chromium-1148"))

    assert {:ok, line} = Preflight.run(root: dir, free: 40 * @gib, browsers_path: cache)
    assert line =~ "browser"
  end

  # protects: a host prepared with only the headless shell (deployment/FR-358) is not blocked
  @tag scenario: "testing/FR-1236/S2"
  test "a cache holding only the headless shell passes", %{dir: dir} do
    assets!(dir, %{}, %{})
    playwright!(dir, "1148", "1149")
    cache = Path.join(dir, "cache")
    File.mkdir_p!(Path.join(cache, "chromium_headless_shell-1149"))
    File.mkdir_p!(Path.join(cache, "ffmpeg-1013"))

    assert {:ok, line} = Preflight.run(root: dir, free: 40 * @gib, browsers_path: cache)
    assert line =~ "browser"
  end

  @tag scenario: "testing/FR-1236/S2"
  test "a cache with neither browser is a gap naming the headless shell install", %{dir: dir} do
    assets!(dir, %{}, %{})
    playwright!(dir, "1148", "1149")
    cache = Path.join(dir, "cache")
    File.mkdir_p!(Path.join(cache, "ffmpeg-1013"))

    assert {:gaps, [_head, line]} =
             Preflight.run(root: dir, free: 40 * @gib, browsers_path: cache)

    assert line =~ "chromium_headless_shell-1149"
    assert line =~ "playwright install chromium-headless-shell"
  end

  @tag scenario: "testing/FR-1236/S3"
  test "a database that refuses connections ends the prepush at 75 before any step", %{
    dir: dir,
    closed: port
  } do
    GitFixture.repo!(dir, %{"a.txt" => "a\n"})

    # The work, not the clock: the exit code, the input it names, and no step
    # run. The seconds it takes are the benchmark's below.
    exit = catch_exit(prepush(free: 40 * @gib, preflight: [database: {"127.0.0.1", port}]))

    assert exit == {:shutdown, 75}
    assert_received {:mix_shell, :error, [text]}
    assert text =~ "127.0.0.1:#{port}"
    refute ran?(dir)
  end

  @tag scenario: "testing/FR-1236/S3"
  test "a check that does not answer in its timeout is a gap, and the checks run side by side", %{
    dir: dir
  } do
    GitFixture.repo!(dir, %{"a.txt" => "a\n"})
    {:ok, silent} = :gen_tcp.listen(0, ip: {127, 0, 0, 1}, active: false)
    {:ok, port} = :inet.port(silent)
    # The listener accepts the connection into its backlog and never replies.
    result =
      Preflight.run(root: dir, free: 40 * @gib, database: {"127.0.0.1", port}, timeout: 300)

    assert {:gaps, [_head, line]} = result
    assert line =~ "127.0.0.1:#{port}"
    :gen_tcp.close(silent)
  end

  test "a local check slower than the database timeout is no gap", %{dir: dir} do
    GitFixture.repo!(dir, %{"a.txt" => "a\n"})

    free = fn ->
      {_, 0} = System.cmd("sh", ["-c", "sleep 0.6"])
      40 * @gib
    end

    assert {:ok, line} = Preflight.run(root: dir, free: free, database: nil, timeout: 100)
    assert line =~ "disk"
  end

  @tag scenario: "testing/FR-1236/S4"
  test "a prepared checkout passes, its line names each check, and the steps run", %{dir: dir} do
    assets!(dir, %{"node_modules/a" => package("1.0.0")}, %{"node_modules/a" => package("1.0.0")})

    {:ok, server} = :gen_tcp.listen(0, ip: {127, 0, 0, 1}, active: false, reuseaddr: true)
    {:ok, port} = :inet.port(server)
    answer = Task.async(fn -> reply(server) end)

    prepush(free: 40 * @gib, preflight: [database: {"127.0.0.1", port}])

    assert_received {:mix_shell, :info, ["preflight: ok" <> _ = line]}

    for check <- ~w(deps npm browser database disk mise), do: assert(line =~ check)
    assert ran?(dir)
    Task.shutdown(answer, :brutal_kill)
  end

  # A wall-clock bound in a gate-tier test grades the host's load, not the
  # preflight (`testing/FR-1358`); the benchmark tier holds the seconds of
  # `testing/FR-1236/S3` and `S4`, and `mix test.live` runs them.
  describe "the preflight's seconds" do
    @describetag :benchmark

    @tag scenario: "testing/FR-1236/S3"
    test "a refused database ends the prepush within 10 seconds", %{dir: dir, closed: port} do
      GitFixture.repo!(dir, %{"a.txt" => "a\n"})

      {micros, exit} =
        :timer.tc(fn ->
          catch_exit(prepush(free: 40 * @gib, preflight: [database: {"127.0.0.1", port}]))
        end)

      assert exit == {:shutdown, 75}
      assert micros < 10_000_000
    end

    @tag scenario: "testing/FR-1236/S3"
    test "a silent database is a gap within 2 seconds", %{dir: dir} do
      GitFixture.repo!(dir, %{"a.txt" => "a\n"})
      {:ok, silent} = :gen_tcp.listen(0, ip: {127, 0, 0, 1}, active: false)
      {:ok, port} = :inet.port(silent)

      {micros, result} =
        :timer.tc(fn ->
          Preflight.run(root: dir, free: 40 * @gib, database: {"127.0.0.1", port}, timeout: 300)
        end)

      assert {:gaps, _} = result
      assert micros < 2_000_000
      :gen_tcp.close(silent)
    end

    @tag scenario: "testing/FR-1236/S4"
    test "a prepared checkout passes its preflight and its step within 10 seconds", %{dir: dir} do
      assets!(dir, %{"node_modules/a" => package("1.0.0")}, %{
        "node_modules/a" => package("1.0.0")
      })

      {:ok, server} = :gen_tcp.listen(0, ip: {127, 0, 0, 1}, active: false, reuseaddr: true)
      {:ok, port} = :inet.port(server)
      answer = Task.async(fn -> reply(server) end)

      {micros, _} =
        :timer.tc(fn -> prepush(free: 40 * @gib, preflight: [database: {"127.0.0.1", port}]) end)

      assert ran?(dir)
      assert micros < 10_000_000
      Task.shutdown(answer, :brutal_kill)
    end
  end

  defp tools!(dir) do
    GitFixture.repo!(dir, %{
      "tools/package-lock.json" => lock(%{"node_modules/a" => package("1.0.0")}),
      "a.txt" => "a\n"
    })
  end

  defp step(npm),
    do: %Gatehouse.Step{name: "s", run: fn _ -> :ok end, fix: {:edit, "x"}, npm: npm}

  @tag scenario: "testing/FR-1236/S5"
  test "a lock no step lists passes unnamed, one a step lists exits 75 naming it", %{dir: dir} do
    tools!(dir)

    assert {:ok, text} = Preflight.run(root: dir, free: 40 * @gib, steps: [step([])])
    refute text =~ "tools/package-lock.json"

    assert {:ok, _} = Preflight.run(root: dir, free: 40 * @gib, steps: [step(["assets"])])

    assert {:gaps, [_head, line]} =
             Preflight.run(root: dir, free: 40 * @gib, steps: [step(["tools"])])

    assert line =~ "tools/node_modules is missing"
    assert line =~ "npm ci --prefix tools"
  end

  @tag scenario: "testing/FR-1236/S5"
  test "a caller that passes no steps has every tracked lock checked", %{dir: dir} do
    tools!(dir)

    assert {:gaps, [_head, line]} = Preflight.run(root: dir, free: 40 * @gib)
    assert line =~ "npm ci --prefix tools"
  end

  @tag scenario: "testing/FR-1236/S5"
  test "the browser of a lock no step lists is not asked for", %{dir: dir} do
    GitFixture.repo!(dir, %{
      "tools/package-lock.json" => lock(%{}),
      "tools/node_modules/.package-lock.json" => lock(%{}),
      "tools/node_modules/playwright-core/browsers.json" =>
        JSON.encode!(%{"browsers" => [%{"name" => "chromium", "revision" => "9999"}]}),
      ".gitignore" => "node_modules/\n",
      "a.txt" => "a\n"
    })

    cache = Path.join(dir, "empty-cache")
    File.mkdir_p!(cache)
    opts = [root: dir, free: 40 * @gib, browsers_path: cache]

    assert {:ok, _} = Preflight.run([steps: [step([])]] ++ opts)
    assert {:gaps, lines} = Preflight.run([steps: [step(["tools"])]] ++ opts)
    assert Enum.any?(lines, &(&1 =~ "Playwright browser"))
  end

  describe "testing/FR-1412 static assets" do
    defp web!(dir, build) do
      GitFixture.repo!(dir, %{
        "apps/web/mix.exs" => """
        defmodule Web.MixProject do
          use Mix.Project
          def project, do: [app: :web, version: "0.1.0", aliases: ["assets.build": [&build/1]]]
          defp build(_args), do: #{build}
        end
        """,
        "apps/web/assets/js/app.js" => "console.log(1)\n",
        ".gitignore" => "_build/\npriv/static/assets/\n",
        "a.txt" => "a\n"
      })
    end

    @writes ~s|(File.mkdir_p!("priv/static/assets"); File.write!("priv/static/assets/app.js", "built"))|

    @tag scenario: "testing/FR-1412/S1"
    test "a fresh worktree gets its assets built", %{dir: dir} do
      web!(dir, @writes)

      assert {:ok, text} = Preflight.run(root: dir, free: 40 * @gib)
      assert text =~ "environment: built the static assets of apps/web"
      assert File.read!(Path.join(dir, "apps/web/priv/static/assets/app.js")) == "built"
    end

    @tag scenario: "testing/FR-1412/S2"
    test "built assets that are current are left alone", %{dir: dir} do
      web!(dir, ~s|Mix.raise("built again")|)
      built = Path.join(dir, "apps/web/priv/static/assets/app.js")
      File.mkdir_p!(Path.dirname(built))
      File.write!(built, "old")
      later = System.os_time(:second) + 60
      File.touch!(built, later)

      assert {:ok, text} = Preflight.run(root: dir, free: 40 * @gib)
      refute text =~ "apps/web"
      assert File.read!(built) == "old"

      File.touch!(Path.join(dir, "apps/web/assets/js/app.js"), later + 60)
      assert {:gaps, _lines} = Preflight.run(root: dir, free: 40 * @gib)
    end

    @tag scenario: "testing/FR-1412/S3"
    test "a failing build stops the gate", %{dir: dir} do
      web!(dir, ~s|Mix.raise("esbuild failed")|)

      assert {:gaps, [_head, line]} = Preflight.run(root: dir, free: 40 * @gib)
      assert line =~ "apps/web"
      assert line =~ "mix assets.build"

      assert catch_exit(prepush(free: 40 * @gib)) == {:shutdown, 75}
      assert_received {:mix_shell, :error, [text]}
      assert text =~ "(cd apps/web && mix assets.build)"
      refute ran?(dir)
    end
  end

  defp reply(server) do
    with {:ok, socket} <- :gen_tcp.accept(server, 5_000) do
      {:ok, _request} = :gen_tcp.recv(socket, 8, 2_000)
      :gen_tcp.send(socket, "N")
      :gen_tcp.close(socket)
    end
  end
end
