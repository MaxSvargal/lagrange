# protects: `mix host.probe --loop` reads, as the loop owner and through the remote, every tool, kernel facility, engine and sign-in a loop run needs, prints one row per item with the command that moves a failure forward, runs no agent CLI command but `claude auth status --json`, and fails when a row fails, asking a pool account that is another user's sign-in as that user (deployment/FR-251/S1 to S6, SCR-003 S6, deployment/FR-255/S4, deployment/FR-499/S1 to S2: a host whose rows name `assets` starts the Playwright browser once and names the shared libraries it lacks)
defmodule LagrangeHost.HostProbeLoopTest do
  # Sync: cwd -- the task reads the declaration from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fixtures Path.expand("fixtures", __DIR__)

  @defaults %{
    "uv" => ~S|echo "uv 0.10.9 (abc 2026-01-01)"|,
    "node" => "echo v22.23.4",
    "openspec" => "echo 1.11.0",
    "erl" => "echo 29",
    "elixir" => ~S|echo "Elixir 1.20.4 (compiled with Erlang/OTP 29)"|,
    "inotifywait" => "exit 0",
    "bwrap" => "exit 0",
    "psql" => "echo 1",
    "git" => "echo 'abc refs/heads/develop'",
    "socat" => "exit 0",
    "systemctl" => ~S|[ "$1 $2" = "--user is-active" ] && echo active|,
    "mix" => "echo '* phx_new-1.8.14'",
    "claude" => ~S|echo '{"loggedIn": true}'|,
    "docker" => """
    case "$1" in
      info) echo "[name=seccomp,profile=builtin name=rootless]" ;;
      buildx) [ -n "$DOCKER_HOST" ] && echo "github.com/docker/buildx v0.30.1" || { echo "unknown command buildx" >&2; exit 1; } ;;
    esac
    """
  }

  @sudo """
  #!/bin/sh
  [ "$1" = "-n" ] && [ "$2" = "/usr/local/bin/lagrange-as" ] || { echo "sudo: unexpected argv: $*" >&2; exit 64; }
  acct=$3
  shift 3
  [ -e "$STUB_DIR/testenv_$acct" ] && export LAGRANGE_TEST_DATABASE_URL=ecto://x
  exec env "LAGRANGE_PROC=$STUB_DIR/proc/$acct" "HOME=$STUB_DIR/homes/$acct" "PATH=$STUB_DIR/bin/$acct:$STUB_DIR/sys" "$@"
  """

  defp setup_host(dir, opts) do
    root = Path.join(dir, "repo")
    File.cp_r!(Path.join(@fixtures, "loop_host"), root)

    File.write!(Path.join(root, "mise.toml"), """
    [tools]
    erlang = "29.1.2"
    elixir = "1.20.4-otp-29"
    node = "22.23.4"
    uv = "0.10.9"
    "npm:@fission-ai/openspec" = "1.11.0"
    """)

    if opts[:watch], do: watch!(root)

    record = Path.join(dir, "lagrange-source")
    %{commit: commit} = LagrangeHost.Source.read(root, LagrangeHost.Source.checkout(), %{})
    File.write!(record, "commit #{commit}\nref main\ntags all\n")

    File.write!(
      Path.join(root, "ops/ansible/inventory/group_vars/all/source.yml"),
      "lagrange_loop_source_file: #{record}\n"
    )

    if floor = opts[:floor] do
      File.write!(
        Path.join(root, "ops/ansible/inventory/group_vars/all/sysctls.yml"),
        "lagrange_sysctls:\n  fs.inotify.max_user_watches: \"#{floor}\"\n"
      )
    end

    sys = Path.join(dir, "sys")
    File.mkdir_p!(sys)

    for host_dir <- ["/usr/bin", "/bin", "/sbin"],
        name <- File.ls!(host_dir),
        not Map.has_key?(@defaults, name),
        not File.exists?(Path.join(sys, name)) do
      File.write!(Path.join(sys, name), "#!/bin/sh\nexec #{host_dir}/#{name} \"$@\"\n")
      File.chmod!(Path.join(sys, name), 0o755)
    end

    File.mkdir_p!(Path.join(dir, "sudo"))
    File.write!(Path.join(dir, "sudo/sudo"), @sudo)
    File.chmod!(Path.join(dir, "sudo/sudo"), 0o755)
    File.write!(Path.join(dir, "log"), "")

    for acct <- ["dev1"] do
      proc = Path.join(dir, "proc/#{acct}/sys/fs/inotify")
      File.mkdir_p!(proc)

      File.write!(
        Path.join(proc, "max_user_watches"),
        "#{get_in(opts, [:watches, acct]) || 524_288}\n"
      )

      File.mkdir_p!(Path.join(dir, "homes/#{acct}/loops/lagrange/.git"))
      File.mkdir_p!(Path.join(dir, "homes/#{acct}/.local/state/lagrange"))
      seed_skill(dir, acct, get_in(opts, [:skill, acct]) || :local)
      File.touch!(Path.join(dir, "homes/#{acct}/.local/state/lagrange/loop_setup.lagrange"))
      bin = Path.join(dir, "bin/#{acct}")
      File.mkdir_p!(bin)

      for {name, default} <- @defaults,
          name not in Map.get(opts[:missing] || %{}, acct, []) do
        body = Map.get(opts[:answers] || %{}, {acct, name}, default)
        path = Path.join(bin, name)
        File.write!(path, "#!/bin/sh\necho \"#{acct} #{name} $*\" >> \"$STUB_LOG\"\n#{body}\n")
        File.chmod!(path, 0o755)
      end
    end

    for acct <- opts[:test_env] || [], do: File.touch!(Path.join(dir, "testenv_#{acct}"))
    root
  end

  defp watch!(root) do
    loop = Path.join(root, "ops/ansible/inventory/group_vars/all/loop.yml")

    File.write!(
      loop,
      String.replace(File.read!(loop), "branch: develop}", "branch: develop, watch: true}")
    )
  end

  defp seed_skill(_dir, _acct, :none), do: :ok

  defp seed_skill(dir, acct, :local) do
    skill = Path.join(dir, "homes/#{acct}/loops/lagrange/.claude/skills/lagrange-lane-protocol")
    File.mkdir_p!(skill)
    File.touch!(Path.join(skill, "SKILL.md"))
  end

  defp seed_skill(dir, acct, kind) when kind in [:plugin, :plugin_compact] do
    home = Path.join(dir, "homes/#{acct}")
    claude = Path.join(home, "loops/lagrange/.claude")
    File.mkdir_p!(claude)
    install = Path.join(home, ".claude/plugins/cache/demo-plugin")
    skill = Path.join(install, "priv/claude_plugin/skills/lagrange-lane-protocol")
    File.mkdir_p!(skill)
    File.touch!(Path.join(skill, "SKILL.md"))

    settings = %{"enabledPlugins" => %{"demo-plugin@demo-market" => true}}

    list = %{
      "version" => 2,
      "plugins" => %{
        "demo-plugin@demo-market" => [%{"scope" => "user", "installPath" => install}]
      }
    }

    encode =
      if kind == :plugin_compact,
        do: &JSON.encode!/1,
        else: fn term ->
          term
          |> JSON.encode!()
          |> String.replace(~r/[{,](?=")/, "\\0\n")
          |> String.replace("}", "\n}")
        end

    File.write!(Path.join(claude, "settings.json"), encode.(settings))
    File.write!(Path.join(home, ".claude/plugins/installed_plugins.json"), encode.(list))
  end

  # Runs the task in `root` with a remote that executes each ssh command locally against the stubs.
  defp probe(dir, root, args, extra_env \\ []) do
    runner = fn "ssh", [_target, command], opts ->
      # The caller's own CLAUDE_CONFIG_DIR must not reach the probe: it would point the plugin list at the caller's home.
      env =
        [{"STUB_DIR", dir}, {"STUB_LOG", Path.join(dir, "log")}, {"CLAUDE_CONFIG_DIR", nil}] ++
          extra_env

      path = Path.join(dir, "sudo") <> ":" <> System.get_env("PATH")

      System.cmd("sh", ["-c", command],
        env: [{"PATH", path} | env],
        into: Keyword.fetch!(opts, :into),
        stderr_to_stdout: true
      )
    end

    File.cd!(root, fn ->
      out =
        capture_io(fn ->
          result =
            try do
              Mix.Tasks.Host.Probe.run(["--loop" | args], runner: runner)
              :ok
            rescue
              e in Mix.Error -> {:error, e.message}
            end

          send(self(), {:result, result})
        end)

      receive do
        {:result, result} -> {out, result}
      end
    end)
  end

  defp calls(dir), do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  describe "deployment/FR-251/S3" do
    @describetag scenario: "deployment/FR-251/S3"

    test "a ready host prints one ok object per account and item and succeeds", %{tmp_dir: dir} do
      root = setup_host(dir, [])

      {out, result} = probe(dir, root, ["--json"])

      assert result == :ok, out
      rows = out |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)
      assert Enum.all?(rows, &(&1["status"] == "ok")), out

      for acct <- ["dev1"],
          item <- ["uv", "node", "bwrap", "docker", "buildx", "socat"] do
        assert Enum.any?(rows, &(&1["item"] == "#{acct}:#{item}")), "#{acct}:#{item} in #{out}"
      end

      refute Enum.any?(rows, &String.starts_with?(&1["item"], "dev2:")), out
    end
  end

  describe "deployment/FR-251/S1" do
    @describetag scenario: "deployment/FR-251/S1"

    test "a missing tool names the loop owner, the tool and the pin", %{tmp_dir: dir} do
      root = setup_host(dir, missing: %{"dev1" => ["uv"]})

      {out, result} = probe(dir, root, [])

      assert out =~ ~r/^fail dev1:uv .*0\.10\.9/m, out
      assert out =~ "next: mix host.converge --host dev"
      assert out =~ ~r/^ok dev1:node /m, out
      assert {:error, _} = result
    end
  end

  describe "deployment/FR-251/S2" do
    @describetag scenario: "deployment/FR-251/S2"

    test "each Claude account is asked once with its directory, and a signed-out one names its sign-in",
         %{tmp_dir: dir} do
      answer = ~S"""
      echo "dir=${CLAUDE_CONFIG_DIR-unset}" >> "$STUB_LOG"
      case "$CLAUDE_CONFIG_DIR" in
        */claude/dev2) echo '{"loggedIn": false}' ;;
        *) echo '{"loggedIn": true}' ;;
      esac
      """

      root = setup_host(dir, answers: %{{"dev1", "claude"} => answer})
      fresh = Path.join(dir, "homes/dev1/.config/lagrange/claude/dev2")

      {out, result} = probe(dir, root, [])

      assert out =~ ~r/^ok dev1:agent-cli:dev1 /m, out
      assert out =~ ~r/^fail dev1:agent-cli:dev2 /m, out
      assert out =~ "next: sudo -u dev1 -i env CLAUDE_CONFIG_DIR=#{fresh} claude /login", out
      assert {:error, _} = result

      assert Enum.filter(calls(dir), &(&1 =~ ~r/^(dev1 claude |dir=)/)) == [
               "dev1 claude auth status --json",
               "dir=unset",
               "dev1 claude auth status --json",
               "dir=#{fresh}"
             ]
    end
  end

  describe "deployment/FR-251/S4" do
    @describetag scenario: "deployment/FR-251/S4"

    test "a low watch limit and a bwrap that cannot create a namespace fail with the numbers", %{
      tmp_dir: dir
    } do
      root =
        setup_host(dir,
          answers: %{
            {"dev1", "bwrap"} => "echo 'bwrap: Operation not permitted' >&2; exit 1"
          },
          watches: %{"dev1" => 8192}
        )

      {out, result} = probe(dir, root, [])

      assert out =~ ~r/^fail dev1:inotify-watches .*8192.*524288/m, out
      assert out =~ ~r/^fail dev1:bwrap .*kernel\.apparmor_restrict_unprivileged_userns/m, out
      assert {:error, _} = result
    end

    test "the floor is the role's value from the declaration, not a constant", %{tmp_dir: dir} do
      root = setup_host(dir, floor: 1_048_576)

      {out, result} = probe(dir, root, [])

      assert out =~ ~r/^fail dev1:inotify-watches .*524288.*1048576/m, out
      assert {:error, _} = result
    end
  end

  describe "deployment/FR-251/S5" do
    @describetag scenario: "deployment/FR-251/S5"

    test "docker that does not answer and a named test server", %{tmp_dir: dir} do
      root =
        setup_host(dir,
          test_env: ["dev1"],
          answers: %{
            {"dev1", "docker"} => "echo 'Cannot connect to the Docker daemon' >&2; exit 1"
          }
        )

      {out, result} = probe(dir, root, [])

      assert out =~ ~r/^fail dev1:docker .*docker\.service/m, out
      assert out =~ ~r/^warn dev1:test-server .*LAGRANGE_TEST_DATABASE_URL/m, out
      assert out =~ "next: mix host.converge --host dev"
      assert {:error, _} = result
    end

    test "docker that is not rootless", %{tmp_dir: dir} do
      root =
        setup_host(dir,
          answers: %{
            {"dev1", "docker"} =>
              "case \"$1\" in info) echo '[name=seccomp]' ;; buildx) echo ok ;; esac"
          }
        )

      {out, result} = probe(dir, root, [])

      assert out =~ ~r/^fail dev1:docker .*rootless/m, out
      assert {:error, _} = result
    end
  end

  describe "deployment/FR-251/S6" do
    @describetag scenario: "deployment/FR-251/S6"

    test "a pool account that is the sign-in of another user is asked as that user alone",
         %{tmp_dir: dir} do
      root = setup_host(dir, [])
      loop = Path.join(root, "ops/ansible/inventory/group_vars/all/loop.yml")
      File.write!(loop, String.replace(File.read!(loop), "  - {name: dev2}", "  - {user: dev2}"))

      bin = Path.join(dir, "bin/dev2")
      File.mkdir_p!(bin)
      File.mkdir_p!(Path.join(dir, "homes/dev2"))

      File.write!(Path.join(bin, "claude"), ~S"""
      #!/bin/sh
      echo "dev2 claude $* dir=${CLAUDE_CONFIG_DIR-unset}" >> "$STUB_LOG"
      echo '{"loggedIn": false}'
      """)

      File.chmod!(Path.join(bin, "claude"), 0o755)

      {out, result} = probe(dir, root, [])

      assert out =~ ~r/^ok dev1:agent-cli:dev1 /m, out
      refute out =~ "dev1:agent-cli:dev2", out
      assert out =~ ~r/^fail dev2:agent-cli:dev2 /m, out
      assert out =~ "next: sudo -u dev2 -i claude /login", out
      assert {:error, _} = result

      assert Enum.filter(calls(dir), &(&1 =~ ~r/^dev[12] claude /)) == [
               "dev1 claude auth status --json",
               "dev2 claude auth status --json dir=unset"
             ]

      assert Enum.filter(calls(dir), &String.starts_with?(&1, "dev2 ")) ==
               ["dev2 claude auth status --json dir=unset"]
    end
  end

  describe "SCR-003 S6" do
    @describetag subject: "LagrangeHost.LoopProbe.items/4"

    test "socat, buildx for the rootless engine and the phx_new archive are read back", %{
      tmp_dir: dir
    } do
      root =
        setup_host(dir,
          missing: %{"dev1" => ["socat"]},
          answers: %{
            {"dev1", "mix"} => "echo '* hex-2.4.1'",
            {"dev1", "docker"} => """
            case "$1" in
              info) echo "[name=rootless]" ;;
              buildx) echo "unknown command buildx" >&2; exit 1 ;;
            esac
            """
          }
        )

      {out, result} = probe(dir, root, [])

      assert out =~ ~r/^fail dev1:socat /m, out
      assert out =~ ~r/^fail dev1:buildx /m, out
      assert out =~ ~r/^fail dev1:phx_new /m, out
      assert out =~ ~r/^ok dev1:uv /m, out
      assert {:error, _} = result
    end

    test "the phx_new archive is read from the account's own Mix home, not the toolchain's", %{
      tmp_dir: dir
    } do
      root =
        setup_host(dir,
          answers: %{
            {"dev1", "mix"} => """
            if [ -n "$MIX_HOME$MIX_ARCHIVES" ]; then echo '* hex-2.4.1'; else echo '* phx_new-1.8.16'; fi
            """
          }
        )

      toolchain = [
        {"MIX_HOME", "/opt/mise/elixir/.mix"},
        {"MIX_ARCHIVES", "/opt/mise/elixir/.mix/archives"}
      ]

      {out, _result} = probe(dir, root, [], toolchain)

      assert out =~ ~r/^ok dev1:phx_new /m, out
    end

    test "buildx is read with the account's own engine socket", %{tmp_dir: dir} do
      root = setup_host(dir, [])

      {_out, :ok} = probe(dir, root, [])

      assert Enum.any?(calls(dir), &(&1 =~ "dev1 docker buildx version"))
    end
  end

  describe "LagrangeHost.LoopProbe.items/4" do
    @tag subject: "LagrangeHost.LoopProbe.items/4/script-as-plain-argument"
    test "the script reaches the account as a plain argument, with no login shell to expand it",
         %{tmp_dir: dir} do
      root = setup_host(dir, [])

      {out, :ok} = probe(dir, root, [])

      refute out =~ "unexpected argv", out
      refute out =~ "no row", out
      assert out =~ ~r/^ok dev1:uv /m, out
    end
  end

  describe "LagrangeHost.LoopProbe.items/4/unit" do
    @describetag subject: "LagrangeHost.LoopProbe.items/4/unit"

    @inactive %{
      {"dev1", "systemctl"} => ~S|[ "$1 $2" = "--user is-active" ] && { echo inactive; exit 3; }|
    }

    test "an active unit is ok and is read under the checkout's unit name", %{tmp_dir: dir} do
      root = setup_host(dir, [])

      {out, :ok} = probe(dir, root, [])

      assert out =~ ~r/^ok dev1:unit:lagrange lagrange-loop-lagrange\.service is active/m, out

      assert Enum.any?(
               calls(dir),
               &(&1 == "dev1 systemctl --user is-active lagrange-loop-lagrange.service")
             )
    end

    test "an inactive unit warns without watch and fails with it", %{tmp_dir: dir} do
      root = setup_host(dir, answers: @inactive)

      {out, :ok} = probe(dir, root, [])
      assert out =~ ~r/^warn dev1:unit:lagrange .*inactive/m, out

      watch!(root)
      {out, result} = probe(dir, root, [])
      assert out =~ ~r/^fail dev1:unit:lagrange .*inactive.*watch/m, out
      assert {:error, _} = result
    end
  end

  describe "deployment/FR-253/S5" do
    @describetag scenario: "deployment/FR-253/S5"

    defp digest(path),
      do: Base.encode16(:crypto.hash(:sha256, File.read!(path)), case: :lower) <> "  -"

    defp stamp(dir, acct),
      do: Path.join(dir, "homes/#{acct}/.local/state/lagrange/loop_setup.lagrange")

    defp write_state(dir, acct, stamp_body) do
      lock = Path.join(dir, "homes/#{acct}/loops/lagrange/mix.lock")
      profile = Path.join(dir, "homes/#{acct}/.config/lagrange/loop_host.exs")
      File.mkdir_p!(Path.dirname(profile))
      File.write!(lock, "%{}\n")
      File.write!(profile, "[lanes: 1]\n")
      File.write!(stamp(dir, acct), stamp_body.(lock, profile))
    end

    test "a missing stamp and a stamp older than the lock file or profile warn, a current one is ok",
         %{tmp_dir: dir} do
      git = ~S|case "$*" in *rev-parse*) echo c0ffee ;; *) echo 'abc refs/heads/develop' ;; esac|
      root = setup_host(dir, answers: %{{"dev1", "git"} => git})
      File.rm!(stamp(dir, "dev1"))

      {out, :ok} = probe(dir, root, [])
      assert out =~ ~r/^warn dev1:clone:lagrange .*no successful setup/m, out

      write_state(dir, "dev1", fn _, _ -> "stale\n" end)
      {out, :ok} = probe(dir, root, [])
      assert out =~ ~r/^warn dev1:clone:lagrange .*changed since its last successful setup/m, out

      write_state(dir, "dev1", fn lock, profile ->
        digest(lock) <> " " <> digest(profile) <> "\n"
      end)

      {out, :ok} = probe(dir, root, [])
      assert out =~ ~r/^warn dev1:clone:lagrange .*changed since its last successful setup/m, out

      write_state(dir, "dev1", fn lock, profile ->
        digest(lock) <> " " <> digest(profile) <> " c0ffee\n"
      end)

      {out, :ok} = probe(dir, root, [])
      assert out =~ ~r/^ok dev1:clone:lagrange /m, out
    end
  end

  describe "deployment/FR-255/S4 compact" do
    @describetag scenario: "deployment/FR-255/S4"

    test "single-line JSON in settings and the plugin list resolves the skill", %{tmp_dir: dir} do
      root = setup_host(dir, skill: %{"dev1" => :plugin_compact})

      {out, :ok} = probe(dir, root, [])

      assert out =~ ~r/^ok dev1:skill:lagrange .*installed plugin demo-plugin@demo-market/m, out
    end
  end

  describe "deployment/FR-255/S4" do
    @describetag scenario: "deployment/FR-255/S4"

    test "the skill from a local copy or an installed enabled plugin is ok, anything else fails",
         %{tmp_dir: dir} do
      root = setup_host(dir, skill: %{"dev1" => :plugin})

      {out, :ok} = probe(dir, root, [])
      assert out =~ ~r/^ok dev1:skill:lagrange .*installed plugin demo-plugin@demo-market/m, out

      bare = Path.join(dir, "bare")
      File.mkdir_p!(bare)
      root = setup_host(bare, skill: %{"dev1" => :none})
      File.mkdir_p!(Path.join(bare, "homes/dev1/loops/lagrange/.claude"))

      File.write!(
        Path.join(bare, "homes/dev1/loops/lagrange/.claude/settings.json"),
        ~s({\n  "enabledPlugins": {\n    "demo-plugin@demo-market": true\n  }\n}\n)
      )

      {out, result} = probe(bare, root, [])

      assert out =~ ~r/^fail dev1:skill:lagrange .*lagrange-lane-protocol/m, out
      assert out =~ "next: mix host.converge --host dev"
      assert {:error, _} = result
    end
  end

  describe "deployment/FR-499" do
    @describetag subject: "LagrangeHost.LoopProbe.items/4"

    @shell ".cache/ms-playwright/chromium_headless_shell-1200/chrome-headless-shell-linux64/chrome-headless-shell"

    defp assets!(root) do
      loop = Path.join(root, "ops/ansible/inventory/group_vars/all/loop.yml")

      File.write!(
        loop,
        String.replace(File.read!(loop), "branch: develop}", "branch: develop, assets: assets}")
      )
    end

    defp shell!(dir, body) do
      path = Path.join(dir, "homes/dev1/" <> @shell)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, "#!/bin/sh\necho \"dev1 shell $*\" >> \"$STUB_LOG\"\n#{body}\n")
      File.chmod!(path, 0o755)
    end

    @tag scenario: "deployment/FR-499/S1"
    test "a row with assets starts the installed browser once, and a host without one is not asked",
         %{tmp_dir: dir} do
      root = setup_host(dir, [])
      {out, :ok} = probe(dir, root, [])
      refute out =~ ~r/dev1:browser /, out

      assets!(root)
      {out, :ok} = probe(dir, root, [])
      assert out =~ ~r/^warn dev1:browser .*not installed/m, out

      shell!(dir, "exit 0")
      {out, :ok} = probe(dir, root, [])
      assert out =~ ~r/^ok dev1:browser /m, out

      assert Enum.filter(calls(dir), &String.starts_with?(&1, "dev1 shell ")) ==
               ["dev1 shell --headless --dump-dom about:blank"]
    end

    @tag scenario: "deployment/FR-499/S2"
    test "a browser that lacks a shared library fails naming it, with the converge as the next step",
         %{tmp_dir: dir} do
      root = setup_host(dir, [])
      assets!(root)

      shell!(dir, """
      echo "chrome-headless-shell: error while loading shared libraries: libnspr4.so: cannot open shared object file: No such file or directory" >&2
      exit 127
      """)

      {out, result} = probe(dir, root, [])

      assert out =~ ~r/^fail dev1:browser .*lacks the shared libraries libnspr4\.so;/m, out
      assert out =~ "next: mix host.converge --host dev"
      assert {:error, _} = result
    end
  end
end
