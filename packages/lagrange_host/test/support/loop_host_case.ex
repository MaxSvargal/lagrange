defmodule LagrangeHost.LoopHostCase do
  @moduledoc """
  The converge the `loop_host_*_test.exs` modules share: stub bins, a play of
  loop_host task files run through `LagrangeHost.LocalPlay`, and one converge
  per module that each test gets a fresh copy of at the path it was made in.
  """

  import ExUnit.Callbacks, only: [on_exit: 1]

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  def group, do: "id" |> System.cmd(["-gn"]) |> elem(0) |> String.trim()
  def user, do: "id" |> System.cmd(["-un"]) |> elem(0) |> String.trim()

  def git(args, opts \\ []) do
    {out, 0} =
      System.cmd("git", args,
        stderr_to_stdout: true,
        env: [
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"},
          {"GIT_AUTHOR_NAME", "t"},
          {"GIT_AUTHOR_EMAIL", "t@t"},
          {"GIT_COMMITTER_NAME", "t"},
          {"GIT_COMMITTER_EMAIL", "t@t"}
        ],
        cd: opts[:cd] || "."
      )

    String.trim(out)
  end

  @doc "A bare `srv/git/demo.git` with one commit on `develop`, pushed from `work`."
  def seed_mirror(dir) do
    mirror = Path.join(dir, "srv/git/demo.git")
    work = Path.join(dir, "work")
    File.mkdir_p!(Path.dirname(mirror))
    git(~w(init --bare --initial-branch=develop #{mirror}))
    git(~w(init --initial-branch=develop #{work}))
    File.write!(Path.join(work, "mix.lock"), "%{}\n")
    git(~w(add mix.lock), cd: work)
    git(~w(commit -m first), cd: work)
    git(~w(push #{mirror} develop), cd: work)
    mirror
  end

  @doc "Writes `bins` to `dir/bin`, executable, and the `homes` and `log` the stubs use."
  def write_bins(dir, bins) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- bins do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    File.mkdir_p!(Path.join(dir, "homes"))
    File.touch!(Path.join(dir, "log"))
    bin
  end

  @doc """
  Runs the loop_host task `files` on localhost from `dir` with `vars`.
  `env` is added to the play's environment and `args` to `ansible-playbook`.
  Flunks before the play when it would write a default under a real host
  path that `vars` leave set (`real_paths/2`). A file given as
  `{file, :imported}` is imported tagged `loop_host`, as the generated loop
  play does. The watch floor's system drop-ins go under `dir/systemd` unless
  `vars` name a place, and the loop account is this user unless they name one.
  """
  def play(dir, vars, files, env, args \\ []) do
    vars =
      vars
      |> Map.put_new("lagrange_loop_watch_units", Path.join(dir, "systemd"))
      |> Map.put_new("lagrange_loop_slice_units", Path.join(dir, "systemd"))
      |> Map.put_new("lagrange_loop_owner", %{"name" => user()})

    names =
      Enum.map(files, fn
        {file, :imported} -> file
        file -> file
      end)

    case real_paths(names, vars) do
      [] ->
        :ok

      unset ->
        ExUnit.Assertions.flunk(
          "the play would write the host's own #{Enum.join(unset, ", ")}: " <>
            "override each into the test's tmp_dir"
        )
    end

    include = fn
      {file, :imported} ->
        %{
          "ansible.builtin.import_role" => %{"name" => "loop_host", "tasks_from" => file},
          "tags" => ["loop_host"]
        }

      file ->
        %{"ansible.builtin.include_role" => %{"name" => "loop_host", "tasks_from" => file}}
    end

    run_play(dir, vars, Enum.map(files, include), env, args)
  end

  @doc """
  Runs `tasks` with `vars` in one play on localhost from `dir` under the pinned
  `ansible-core`. An `ANSIBLE_ROLES_PATH` in `env` is searched before the package's roles.
  """
  def run_play(dir, vars, tasks, env, args \\ []) do
    plays = [%{hosts: "localhost", gather_facts: false, vars: vars, tasks: tasks}]
    File.write!(Path.join(dir, "play.yml"), JSON.encode!(plays))

    {roles, env} =
      case List.keytake(env, "ANSIBLE_ROLES_PATH", 0) do
        {{_, path}, rest} -> {path <> ":" <> LagrangeHost.package_roles(), rest}
        nil -> {LagrangeHost.package_roles(), env}
      end

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml) ++ args,
      cd: dir,
      stderr_to_stdout: true,
      env:
        [
          {"ANSIBLE_NOCOLOR", "1"},
          {"PYTHONDONTWRITEBYTECODE", "1"},
          {"ANSIBLE_ROLES_PATH", roles},
          {"GIT_CONFIG_SYSTEM", Path.join(dir, "gitconfig")},
          {"GIT_CONFIG_GLOBAL", Path.join(dir, "gitconfig.global")},
          {"PATH", Path.join(dir, "bin") <> ":" <> System.get_env("PATH")}
        ] ++ env ++ [{"CLAUDE_CONFIG_DIR", nil}]
    )
  end

  @real_root ~r{^/(etc|usr/local|srv|home|root)(/|$)}

  @doc """
  The loop_host defaults under `/etc`, `/usr/local`, `/srv` or a home that a
  task of `files`, or a task file they include, writes as its `dest` or
  `path`, and that `vars` do not override.
  """
  def real_paths(files, vars) do
    set = MapSet.new(Map.keys(vars), &to_string/1)

    files
    |> Enum.reduce(MapSet.new(), &closure/2)
    |> Enum.flat_map(&written/1)
    |> Enum.filter(&Map.has_key?(real_defaults(), &1))
    |> Enum.reject(&MapSet.member?(set, &1))
    |> Enum.uniq()
    |> Enum.sort()
  end

  @doc "Each loop_host default whose value is a path under a real host root, with that path."
  def real_defaults do
    {:ok, defaults} = YamlElixir.read_from_file(Path.join(role_dir(), "defaults/main.yml"))
    for {k, v} <- defaults, is_binary(v), v =~ @real_root, into: %{}, do: {k, v}
  end

  defp role_dir, do: Path.join(LagrangeHost.package_roles(), "loop_host")

  defp closure(file, seen) do
    path = Path.join([role_dir(), "tasks", file])

    if MapSet.member?(seen, file) or not File.exists?(path) do
      seen
    else
      ~r/(?:include|import)_tasks:\s*([\w.]+\.yml)/
      |> Regex.scan(File.read!(path), capture: :all_but_first)
      |> List.flatten()
      |> Enum.reduce(MapSet.put(seen, file), &closure/2)
    end
  end

  defp written(file) do
    ~r/^\s*(?:dest|path):\s*"\{\{\s*(\w+)/m
    |> Regex.scan(File.read!(Path.join([role_dir(), "tasks", file])), capture: :all_but_first)
    |> List.flatten()
  end

  @doc """
  For `setup_all`: runs `build` once in a directory of `module`'s own and
  keeps the result as the template `copy/1` restores.
  """
  def once(module, build) do
    root =
      Path.expand(
        Path.join(["tmp", "loop_host_case", inspect(module), Gatehouse.Tests.TmpDir.run()])
      )

    work = Path.join(root, "work")
    template = Path.join(root, "template")
    File.rm_rf!(root)
    File.mkdir_p!(work)
    on_exit(fn -> File.rm_rf!(root) end)
    built = build.(work)
    File.rename!(work, template)
    Map.merge(built, %{loop_template: template, loop_work: work})
  end

  @doc """
  For `setup`: a fresh copy of the module's template at the path it was
  built in, as `tmp_dir`, cloned copy-on-write where `cp` can, else copied.
  """
  def copy(%{loop_template: template, loop_work: work}) do
    File.rm_rf!(work)

    case System.cmd("cp", clone_flag() ++ ["-Rp", template, work], stderr_to_stdout: true) do
      {_, 0} ->
        :ok

      _refused ->
        File.rm_rf!(work)
        {_, 0} = System.cmd("cp", ["-Rp", template, work])
    end

    %{tmp_dir: work}
  end

  defp clone_flag do
    case :os.type() do
      {:unix, :darwin} -> ["-c"]
      _ -> ["--reflink=auto"]
    end
  end
end

defmodule LagrangeHost.LoopHostCheckoutsCase do
  @moduledoc """
  The converge of the accounts, retire, mirrors and checkouts tasks that the
  checkout, plugin and pool tests share, with its stub bins and readers.
  """

  import LagrangeHost.LoopHostCase

  @bins %{
    "getent" => ~S|#!/bin/sh
case "$1" in
  group) echo "$2:x:$(id -g):$STUB_MEMBERS" ;;
  *) echo "$2:x:$(id -u):$(id -g):$2:$STUB_HOMES/$2:/bin/sh" ;;
esac
|,
    "lagrange-as" => ~S|#!/bin/sh
export STUB_USER="$2"
shift 2
exec "$@"
|,
    "claude" => ~S|#!/bin/sh
echo "claude $*" >> "$STUB_LOG"
if [ -e "$STUB_CLAUDE_FAIL" ]; then echo "marketplace refused: offline" >&2; exit 1; fi
d="${CLAUDE_CONFIG_DIR:-$PWD/.claude}/plugins"
case "$d" in "$STUB_HOMES"/*) ;; *) echo "claude stub refuses to write outside the test: $d" >&2; exit 1 ;; esac
mkdir -p "$d"
case "$2 $3" in
  "marketplace add") printf '{"demo-market":{"source":{"source":"directory","path":"%s"}}}\n' "$4" > "$d/known_marketplaces.json" ;;
esac
case "$2" in
  install) printf '{"version":2,"plugins":{"%s":[{"installPath":"/x"}]}}\n' "$3" > "$d/installed_plugins.json" ;;
esac
|,
    "mix" => ~S|#!/bin/sh
echo "mix $* in $(pwd)" >> "$STUB_LOG"
if [ "$1 $2" = "lagrange.loop setup" ] && [ -e "$STUB_MIX_FAIL" ]; then echo "setup refused: boom" >&2; exit 1; fi
live="$STUB_HOMES/live.$STUB_USER"
if [ "$1 $2" = "lagrange.loop status" ]; then
  if [ -s "$live" ] && [ "$(cat "$live")" -gt 0 ]; then
    echo $(($(cat "$live") - 1)) > "$live"
    echo '{"loops":[{"id":"l1","changes":["c"],"outcome":null}],"runs":[]}'
  else
    [ -e "$live" ] && { rm -f "$live"; echo "ended: live loops" >> "$STUB_LOG"; }
    echo '{"loops":[],"runs":[]}'
  fi
fi
|,
    "ps" => ~S|#!/bin/sh
turn="$STUB_HOMES/turn.$STUB_USER"
if [ ! -s "$turn" ]; then exit 0; fi
n=$(head -n 1 "$turn")
if [ "$n" -le 0 ]; then rm -f "$turn"; echo "ended: turn" >> "$STUB_LOG"; exit 0; fi
{ echo $((n - 1)); tail -n +2 "$turn"; } > "$turn.next" && mv "$turn.next" "$turn"
tail -n +2 "$turn"
|,
    "npm" => ~S|#!/bin/sh
echo "npm $* in $(pwd)" >> "$STUB_LOG"
if [ "$1 $2 $3" = "install -g --prefix" ]; then
  mkdir -p "$4/bin"
  if [ ! -e "$4/bin/claude" ]; then ln -s "$(command -v claude)" "$4/bin/claude"; fi
  exit 0
fi
if [ -e "$STUB_NPM_FAIL" ]; then mkdir -p node_modules; echo "npm ERR! boom" >&2; exit 1; fi
mkdir -p node_modules/playwright-core
printf '{\n  "browsers": [\n    {\n      "name": "chromium",\n      "revision": "1248"\n    },\n    {\n      "name": "chromium-headless-shell",\n      "revision": "1248"\n    },\n    {\n      "name": "webkit",\n      "revision": "2370",\n      "revisionOverrides": {\n        "mac14": "2251"\n      }\n    }\n  ]\n}\n' > node_modules/playwright-core/browsers.json
|,
    "npx" => ~S|#!/bin/sh
echo "npx $* in $(pwd)" >> "$STUB_LOG"
case "$*" in
  *"--version") echo "Version 1.64.1" ;;
  *"playwright install "*)
    shift 2
    for b in "$@"; do
      if [ "$b" = chromium-headless-shell ]; then
        d="$PLAYWRIGHT_BROWSERS_PATH/chromium_headless_shell-1248" bin=headless_shell
      else
        d="$PLAYWRIGHT_BROWSERS_PATH/$b-1248" bin=chrome
      fi
      bin="$d/chrome-linux/$bin"
      mkdir -p "${bin%/*}"
      printf '#!/bin/sh\n' > "$bin"
      chmod +x "$bin"
      if [ ! -e "$STUB_NPX_PARTIAL" ]; then : > "$d/INSTALLATION_COMPLETE"; fi
    done ;;
esac
|,
    "ldd" => ~S|#!/bin/sh
echo "ldd $*" >> "$STUB_LOG"
if [ -e "$STUB_LDD_MISSING" ]; then echo "	libnss3.so => not found"; fi
echo "	libc.so.6 => /lib/libc.so.6"
|,
    "visudo" => ~S|#!/bin/sh
echo "visudo $*" >> "$STUB_LOG"
|,
    "setfacl" => ~S'#!/bin/sh
echo "setfacl $*" >> "$STUB_LOG"
g=${2#g:}
echo "${g%%:*}" > "$STUB_HOMES/acl$(printf %s "$3" | tr / _)"
',
    "getfacl" => ~S'#!/bin/sh
f="$STUB_HOMES/acl$(printf %s "$2" | tr / _)"
[ -e "$f" ] && echo "group:$(cat "$f"):--x"
exit 0
',
    "systemctl" => ~S{#!/bin/sh
echo "systemctl $*" >> "$STUB_LOG"
if [ -e "$STUB_BUS_DOWN.$STUB_USER" ]; then echo "Failed to connect to bus" >&2; exit 1; fi
cmd=$2
shift 2
if [ "$cmd" = show ]; then
  case "$2" in
    WorkingDirectory) echo "$STUB_HOMES/$STUB_USER/loops/demo" ;;
    Environment) echo "MIX_ENV=dev" ;;
  esac
  exit 0
fi
for unit; do
  case "$unit" in -*) continue ;; esac
  state="$STUB_HOMES/on.$STUB_USER.$unit"
  run="$STUB_HOMES/run.$STUB_USER.$unit"
  case "$cmd" in
    is-enabled)
      if [ -e "$STUB_HOMES/static.$STUB_USER.$unit" ]; then echo static; continue; fi
      if [ -e "$state" ]; then echo enabled; else echo disabled; exit 1; fi ;;
    is-active)
      if [ -s "$run" ]; then
        n=$(cat "$run")
        if [ "$n" -le 0 ]; then rm -f "$run"; echo "ended: $unit" >> "$STUB_LOG"; exit 1; fi
        echo $((n - 1)) > "$run"
        exit 0
      fi
      [ -e "$state" ] || [ -e "$run" ] || exit 1 ;;
    enable) if [ -e "$STUB_UNIT_FAIL" ]; then echo "Failed to connect to bus" >&2; exit 1; fi; touch "$state" ;;
    disable) rm -f "$state" ;;
    stop) rm -f "$run" ;;
  esac
done
}
  }

  @doc "Runs `opts[:tasks]`, else accounts_exist, retire, mirrors and checkouts, for `owner` from `dir`."
  def converge(dir, owner, opts \\ []) do
    bin = write_bins(dir, @bins)
    File.mkdir_p!(Path.join(dir, "sudoers.d"))
    unit_fail = Path.join(dir, "unit_fails")
    if opts[:unit_fails], do: File.touch!(unit_fail), else: File.rm(unit_fail)
    claude_fail = Path.join(dir, "claude_fails")
    if opts[:claude_fails], do: File.touch!(claude_fail), else: File.rm(claude_fail)

    for {flag, file} <- [npm_fails: "npm_fails", ldd_missing: "ldd_missing"] do
      if opts[flag], do: File.touch!(Path.join(dir, file)), else: File.rm(Path.join(dir, file))
    end

    fail = Path.join(dir, "mix_fails")
    if opts[:mix_fails], do: File.touch!(fail), else: File.rm(fail)

    play(
      dir,
      %{
        "lagrange_loop_group" => group(),
        "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
        "lagrange_loop_mirror_owner" => user(),
        "lagrange_loop_mirror_root_group" => group(),
        "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
        "lagrange_loop_prepush" => Path.join(bin, "lagrange-prepush"),
        "lagrange_loop_browser" => Path.join(bin, "lagrange-browser"),
        "lagrange_loop_lane_gate" => Path.join(bin, "lagrange-lane-gate"),
        "lagrange_loop_rehearse" => Path.join(bin, "lagrange-rehearse"),
        "lagrange_loop_green" => Path.join(bin, "lagrange-green"),
        "lagrange_loop_deploy" => Path.join(bin, "lagrange-deploy"),
        "lagrange_loop_stable_tag" => Path.join(bin, "lagrange-stable-tag"),
        "lagrange_loop_canary" => Path.join(bin, "lagrange-canary"),
        "lagrange_loop_prepush_owner" => user(),
        "lagrange_loop_pool_sudoers" => Path.join(dir, "sudoers.d/lagrange-loop-pool"),
        "lagrange_loop_repos" => opts[:repos] || [%{"name" => "demo", "branch" => "develop"}],
        "lagrange_loop_owner" => owner,
        "lagrange_loop_claude_accounts" => opts[:claude] || [],
        "lagrange_loop_retired" => opts[:retired] || [],
        "lagrange_loop_retire_wait" => opts[:wait] || 30
      }
      |> Map.merge(opts[:vars] || %{}),
      opts[:tasks] || ~w(accounts_exist.yml retire.yml mirrors.yml checkouts.yml),
      [
        {"STUB_HOMES", Path.join(dir, "homes")},
        {"STUB_LOG", Path.join(dir, "log")},
        {"STUB_MIX_FAIL", fail},
        {"STUB_NPM_FAIL", Path.join(dir, "npm_fails")},
        {"STUB_LDD_MISSING", Path.join(dir, "ldd_missing")},
        {"STUB_CLAUDE_FAIL", claude_fail},
        {"STUB_UNIT_FAIL", unit_fail},
        {"STUB_MEMBERS", Enum.join(opts[:members] || [], ",")},
        {"STUB_BUS_DOWN", Path.join(dir, "bus_down")}
      ] ++ (opts[:env] || []),
      if(opts[:check], do: ["--check"], else: [])
    )
  end

  def advance_mirror(dir, mirror, name) do
    work = Path.join(dir, "work")
    File.write!(Path.join(work, name), "new\n")
    git(~w(add #{name}), cd: work)
    git(~w(commit -m #{name}), cd: work)
    git(~w(push #{mirror} develop), cd: work)
  end

  def seed_clone(dir, mirror) do
    File.mkdir_p!(Path.dirname(clone(dir, "dev1")))
    git(~w(clone --branch develop #{mirror} #{clone(dir, "dev1")}))
  end

  def setups(dir) do
    dir
    |> Path.join("log")
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.count(&(&1 =~ "lagrange.loop setup"))
  end

  def detached?(path) do
    {_, status} = System.cmd("git", ~w(symbolic-ref -q HEAD), cd: path)
    status != 0
  end

  def home(dir, name), do: Path.join([dir, "homes", name])
  def clone(dir, name), do: Path.join([home(dir, name), "loops", "demo"])
  def profile(dir, name), do: Path.join([home(dir, name), ".config/lagrange/loop_host.exs"])

  def publish_marketplace(dir, mirror) do
    work = Path.join(dir, "work")
    File.mkdir_p!(Path.join(work, ".claude-plugin"))
    File.mkdir_p!(Path.join(work, ".claude"))

    File.write!(
      Path.join(work, ".claude-plugin/marketplace.json"),
      ~s({"name": "demo-market", "plugins": [{"name": "demo-plugin", "source": "./p"}]})
    )

    File.write!(
      Path.join(work, ".claude/settings.json"),
      ~s({"enabledPlugins": {"demo-plugin@demo-market": true, "other@elsewhere": true}})
    )

    git(~w(add .), cd: work)
    git(~w(commit -m market), cd: work)
    git(~w(push #{mirror} develop), cd: work)
  end

  def claude_calls(dir) do
    dir
    |> Path.join("log")
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.filter(&(&1 =~ ~r/^claude /))
  end

  def mirror_copy(dir, name) do
    mirror = Path.join(dir, "srv/git/#{name}.git")
    git(~w(init --bare --initial-branch=develop #{mirror}))
    git(~w(push #{mirror} develop), cd: Path.join(dir, "work"))
    mirror
  end

  def unit_on?(dir, user, unit),
    do: File.exists?(Path.join([dir, "homes", "on.#{user}.#{unit}"]))

  def log_index(dir, pattern) do
    dir
    |> Path.join("log")
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.find_index(&(&1 =~ pattern))
  end
end
