defmodule LagrangeHost.HostProbeFixture do
  @moduledoc """
  The stub host a `mix host.probe --loop` test probes: tool scripts, a
  declaration copied from `test/fixtures/loop_host`, and a runner that
  executes the remote's commands locally (`deployment/FR-251`).
  """

  import ExUnit.CaptureIO

  @fixtures Path.expand("../fixtures", __DIR__)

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

  def setup_host(dir, opts) do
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

  def watch!(root) do
    loop = Path.join(root, "ops/ansible/inventory/group_vars/all/loop.yml")

    File.write!(
      loop,
      String.replace(File.read!(loop), "branch: develop}", "branch: develop, watch: true}")
    )
  end

  def seed_skill(_dir, _acct, :none), do: :ok

  def seed_skill(dir, acct, kind) when kind in [:local, :pinned] do
    skills =
      if kind == :local,
        do: ".claude/skills",
        else: "deps/lagrange/packages/gatehouse_openspec/priv/claude_plugin/skills"

    skill = Path.join([dir, "homes/#{acct}/loops/lagrange", skills, "lagrange-lane-protocol"])
    File.mkdir_p!(skill)
    File.touch!(Path.join(skill, "SKILL.md"))
  end

  def seed_skill(dir, acct, kind) when kind in [:plugin, :plugin_compact] do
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
  def probe(dir, root, args, extra_env \\ []) do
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
              e in Mix.Error ->
                send(self(), {:probe_exit, e.mix})
                {:error, e.message}
            end

          send(self(), {:result, result})
        end)

      receive do
        {:result, result} -> {out, result}
      end
    end)
  end

  def calls(dir), do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)
end
