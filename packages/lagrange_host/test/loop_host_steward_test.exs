# protects: coding-loop/FR-366/S2 the loop_host role gives the steward its own account's
# files (policy, environment, sudoers lines for staging rows, service and timer) and none
# of them names a production host or key; an environment that would is refused. It also
# guards the checkout the steward's service names as its WorkingDirectory: a clone of the
# mirror's main owned by the steward, kept on main by each converge, its dependencies
# fetched and compiled as the steward once per mix.lock and HEAD, a failed setup recorded
# without failing the converge, and a second converge that changes nothing.
defmodule LagrangeHost.LoopHostStewardTest do
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase,
    only: [play: 4, run_play: 5, user: 0, group: 0, git: 1, git: 2, write_bins: 2]

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  @production ["prod.example.com", "10.9.8.7"]

  @bins %{
    "lagrange-as" => ~S|#!/bin/sh
shift 2
exec "$@"
|,
    "mix" => ~S|#!/bin/sh
echo "mix $* in $(pwd)" >> "$STUB_LOG"
if [ "$1" = compile ] && [ -e "$STUB_MIX_FAIL" ]; then echo "compile refused: boom" >&2; exit 1; fi
if [ "$1" = compile ]; then mkdir -p "$MIX_BUILD_PATH"; fi
exit 0
|
  }

  defp converge(dir, env, opts \\ []) do
    {vars, stub_env} = steward_vars(dir, env, opts)
    play(dir, vars, ["steward.yml"], stub_env)
  end

  defp steward_vars(dir, env, opts) do
    for d <- ["sudoers.d", "units", "steward"], do: File.mkdir_p!(Path.join(dir, d))
    bin = write_bins(dir, @bins)
    fail = Path.join(dir, "mix_fails")
    if opts[:mix_fails], do: File.touch!(fail), else: File.rm(fail)

    {%{
       "lagrange_steward_create_account" => false,
       "lagrange_steward_file_owner" => user(),
       "lagrange_steward_etc" => Path.join(dir, "etc/lagrange"),
       "lagrange_steward_sudoers" => Path.join(dir, "sudoers.d/lagrange-steward"),
       "lagrange_steward_unit_dir" => Path.join(dir, "units"),
       "lagrange_steward_home" => Path.join(dir, "steward"),
       "lagrange_steward_checkout" => checkout(dir),
       "lagrange_steward_policy" => opts[:policy] || "[allow: []]\n",
       "lagrange_steward_env" => env,
       "lagrange_production_hosts" => @production,
       "lagrange_loop_owner" => %{"name" => "dev1"},
       "lagrange_review_log_dir" => Path.join(dir, "review-log"),
       "lagrange_review_log_group" => group(),
       "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
       "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
       "lagrange_loop_mix_real" => Path.join(bin, "mix"),
       "lagrange_loop_mix" => Path.join(dir, "lagrange-mix"),
       "lagrange_loop_check_hosts" => opts[:check_hosts] || [],
       "lagrange_serve_rows" => [
         %{"name" => "product-staging", "staging" => true},
         %{"name" => "product", "staging" => false}
       ]
     }, [{"STUB_LOG", Path.join(dir, "log")}, {"STUB_MIX_FAIL", fail}]}
  end

  defp checkout(dir), do: Path.join(dir, "steward/lagrange")

  defp files(dir) do
    for sub <- ["etc/lagrange", "sudoers.d", "units"],
        name <- File.ls!(Path.join(dir, sub)),
        into: %{},
        do: {Path.join(sub, name), File.read!(Path.join([dir, sub, name]))}
  end

  # A bare `srv/git/lagrange.git` with one commit on main, pushed from `work`.
  defp seed_mirror(dir) do
    mirror = Path.join(dir, "srv/git/lagrange.git")
    work = Path.join(dir, "work")
    File.mkdir_p!(Path.dirname(mirror))
    git(~w(init --bare --initial-branch=main #{mirror}))
    git(~w(init --initial-branch=main #{work}))
    commit(dir, "mix.lock", "%{}\n")
    mirror
  end

  defp commit(dir, name, text) do
    work = Path.join(dir, "work")
    File.write!(Path.join(work, name), text)
    git(~w(add #{name}), cd: work)
    git(~w(commit -m #{name}), cd: work)
    git(~w(push #{Path.join(dir, "srv/git/lagrange.git")} main), cd: work)
    git(~w(rev-parse HEAD), cd: work)
  end

  defp setups(dir) do
    case File.read(Path.join(dir, "log")) do
      {:ok, text} -> text |> String.split("\n", trim: true) |> Enum.count(&(&1 =~ "mix compile"))
      _ -> 0
    end
  end

  defp working_directory(dir) do
    [_, path] =
      Regex.run(~r/^WorkingDirectory=(.+)$/m, files(dir)["units/lagrange-steward.service"])

    path
  end

  @tag scenario: "coding-loop/FR-517/S1"
  test "the steward's unit runs the check before its start, once", %{tmp_dir: dir} do
    {out, 0} = converge(dir, %{"LAGRANGE_MIRROR" => "/srv/git/lagrange.git"})
    unit = files(dir)["units/lagrange-steward.service"]

    assert [condition] = Regex.scan(~r/^ExecCondition=.*$/m, unit) |> List.flatten(), out
    assert condition =~ "mix lagrange.loop steward --check"
    assert {at, _} = :binary.match(unit, "ExecCondition=")
    assert {start, _} = :binary.match(unit, "ExecStart=")
    assert at < start
  end

  @tag scenario: "coding-loop/FR-12474/S6"
  test "the landing has a unit per repository of the policy, apart from the pass", %{
    tmp_dir: dir
  } do
    {out, 0} = converge(dir, %{"LAGRANGE_MIRROR" => "/srv/git/lagrange.git"})
    files = files(dir)
    unit = files["units/lagrange-landing@.service"]

    assert files["units/lagrange-steward.service"] =~ ~r/^ExecStart=.* --no-land$/m, out
    assert unit =~ ~r/^ExecCondition=.*mix lagrange.loop steward --check$/m
    assert unit =~ ~r/^ExecStart=.*mix lagrange.loop steward --land --repo %i --policy \S+$/m
    assert unit =~ "User=lagrange-steward\n"
    assert unit =~ "\nEnvironment=LAGRANGE_MIX_MAX_WAIT_S=3600\n"
    # Above the landing's own deadline of 5.5 hours, so the pass writes what came of it.
    assert unit =~ "\nTimeoutStartSec=6h\n"

    timer = files["units/lagrange-landing@.timer"]

    # After the end of the last landing: one at a time, and no period the health pass would find missed.
    assert timer =~ "\nOnUnitInactiveSec=5min\n"
    refute timer =~ ~r/OnUnitActiveSec|OnCalendar/
  end

  # A oneshot unit's end kills what its cgroup still runs: a forward left in the background never reaches the check
  # host, and the seat then refuses the landing's own main as an unknown base.
  @tag scenario: "deployment/FR-1935/S1"
  test "a unit that pushes main waits for the mirror's forward", %{tmp_dir: dir} do
    {out, 0} = converge(dir, %{"LAGRANGE_MIRROR" => "/srv/git/lagrange.git"})

    for name <- ~w(lagrange-landing@ lagrange-steward) do
      assert files(dir)["units/#{name}.service"] =~ "\nEnvironment=LAGRANGE_FORWARD_WAIT=1\n", out
    end
  end

  @tag scenario: "coding-loop/FR-366/S2"
  test "the steward's environment and files name no production host or key", %{tmp_dir: dir} do
    {out, 0} = converge(dir, %{"LAGRANGE_MIRROR" => "/srv/git/lagrange.git"})
    files = files(dir)

    assert Map.keys(files) |> Enum.sort() == [
             "etc/lagrange/steward-build.env",
             "etc/lagrange/steward.env",
             "etc/lagrange/steward.exs",
             "sudoers.d/lagrange-steward",
             "units/lagrange-landing@.service",
             "units/lagrange-landing@.timer",
             "units/lagrange-review-daily.service",
             "units/lagrange-review-daily.timer",
             "units/lagrange-review-weekly.service",
             "units/lagrange-review-weekly.timer",
             "units/lagrange-steward.service",
             "units/lagrange-steward.timer"
           ],
           out

    for {name, text} <- files, host <- @production, do: refute(text =~ host, name)
    for {name, text} <- files, do: refute(text =~ ~r/id_(rsa|ed25519)|\.pem|IdentityFile/, name)

    assert files["sudoers.d/lagrange-steward"] =~
             "lagrange-steward ALL=(root) NOPASSWD: /usr/local/sbin/lagrange-serve product-staging *"

    refute files["sudoers.d/lagrange-steward"] =~ "lagrange-serve product *"
    assert files["units/lagrange-steward.service"] =~ "User=lagrange-steward"
    assert files["etc/lagrange/steward.env"] =~ "GATEHOUSE_ACTOR=steward"
  end

  @tag scenario: "deployment/FR-12275/S1"
  test "the steward's environment names the owner's host profile, and a row of its own comes after it",
       %{tmp_dir: dir} do
    {out, 0} = converge(dir, %{"LAGRANGE_LOOP_HOST" => "/srv/other.exs"})
    lines = files(dir)["etc/lagrange/steward.env"] |> String.split("\n")

    assert Enum.filter(lines, &(&1 =~ "LAGRANGE_LOOP_HOST")) == [
             "LAGRANGE_LOOP_HOST=/home/dev1/.config/lagrange/loop_host.exs",
             "LAGRANGE_LOOP_HOST=/srv/other.exs"
           ],
           out
  end

  @tag scenario: "deployment/FR-12306/S1"
  test "a mix the steward starts by name is the loop host's, also behind the toolchain", %{
    tmp_dir: dir
  } do
    {out, 0} = converge(dir, %{}, check_hosts: [%{"host" => "gate@1.2.3.4", "repos" => ["x"]}])
    assert steward_mix(dir) == "the host's mix", out
  end

  @tag scenario: "deployment/FR-12306/S2"
  test "with no check host the steward keeps the toolchain's mix", %{tmp_dir: dir} do
    {out, 0} = converge(dir, %{})
    assert steward_mix(dir) == "the toolchain's mix", out
  end

  # What `mix` is to the steward's account behind `lagrange-as`: its ~/.local/bin, then the toolchain, then the system.
  defp steward_mix(dir) do
    toolchain = Path.join(dir, "toolchain")
    File.mkdir_p!(toolchain)

    for {path, says} <- [
          {Path.join(toolchain, "mix"), "the toolchain's mix"},
          {Path.join(dir, "lagrange-mix"), "the host's mix"}
        ] do
      File.write!(path, "#!/bin/sh\necho \"#{says}\"\n")
      File.chmod!(path, 0o755)
    end

    path = Enum.join([Path.join(dir, "steward/.local/bin"), toolchain, "/usr/bin", "/bin"], ":")
    {said, 0} = System.cmd("/bin/sh", ["-c", "mix"], env: [{"PATH", path}])
    String.trim(said)
  end

  test "the review timers run the daily and the weekly review as the owner of the loops, with a log its group reads",
       %{tmp_dir: dir} do
    {out, 0} = converge(dir, %{})
    files = files(dir)

    assert files["units/lagrange-review-daily.timer"] =~ "OnCalendar=*-*-* 05:30:00 UTC\n", out
    assert files["units/lagrange-review-weekly.timer"] =~ "OnCalendar=Mon *-*-* 06:00:00 UTC\n"

    for kind <- ["daily", "weekly"] do
      unit = files["units/lagrange-review-#{kind}.service"]
      assert unit =~ "User=dev1\nGroup=loopers\nUMask=0007\n"
      assert unit =~ "WorkingDirectory=/home/dev1/loops/lagrange\n"
      assert unit =~ "StandardOutput=append:#{dir}/review-log/review.log\n"
      assert unit =~ "StandardError=append:#{dir}/review-log/review.log\n"
      refute unit =~ "steward.env"

      assert unit =~
               ~s(ExecStart=/bin/sh -lc 'exec mix lagrange.loop review --#{kind} ) <>
                 ~s(--dir "/home/dev1/loops/_loop/reviews" --seats "/home/*/lane-gate/*"'\n)
    end

    assert File.stat!(Path.join(dir, "review-log")).mode |> Bitwise.band(0o7777) == 0o2770
  end

  test "an environment naming a production host is refused", %{tmp_dir: dir} do
    {out, status} = converge(dir, %{"LAGRANGE_DEPLOY" => "ssh://deploy@prod.example.com"})

    assert status != 0
    assert out =~ "names a production host or a key"
    refute File.exists?(Path.join(dir, "etc/lagrange/steward.env"))
  end

  test "an environment carrying a key is refused", %{tmp_dir: dir} do
    {out, status} = converge(dir, %{"PRODUCTION_SSH_KEY" => "/home/x/.ssh/id_ed25519"})

    assert status != 0
    assert out =~ "names a production host or a key"
  end

  test "the steward's environment names the loop's database as the steward's own role, with no password",
       %{tmp_dir: dir} do
    {out, 0} = converge(dir, %{})

    assert files(dir)["etc/lagrange/steward.env"] =~
             "LAGRANGE_LOOP_DATABASE_URL=ecto://lagrange-steward@localhost/lagrange_loop_dev1?socket_dir=/var/run/postgresql\n",
           out
  end

  describe "the checkout of the steward" do
    test "the checkout the WorkingDirectory of the service names is a clone of main of the mirror, compiled once, and a second converge changes nothing",
         %{tmp_dir: dir} do
      mirror = seed_mirror(dir)

      {out, 0} = converge(dir, %{})

      path = working_directory(dir)
      assert path == checkout(dir), out
      assert File.dir?(Path.join(path, ".git")), out
      assert git(~w(remote get-url origin), cd: path) == mirror
      assert git(~w(symbolic-ref --short HEAD), cd: path) == "main"

      assert git(~w(rev-parse HEAD), cd: path) ==
               git(~w(rev-parse main), cd: Path.join(dir, "work"))

      assert File.read!(Path.join(dir, "log")) =~ "mix deps.get in #{path}"
      assert setups(dir) == 1

      {out, 0} = converge(dir, %{})
      assert out =~ ~r/changed=0\s/, out
      assert setups(dir) == 1

      head = commit(dir, "README", "moved\n")
      {out, 0} = converge(dir, %{})
      assert git(~w(rev-parse HEAD), cd: path) == head, out
      assert git(~w(symbolic-ref --short HEAD), cd: path) == "main"
      assert setups(dir) == 2
    end

    test "a checkout left off main is put back on it, and one holding its own commit is kept and named",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      {_, 0} = converge(dir, %{})
      path = checkout(dir)

      git(~w(checkout --quiet --detach HEAD), cd: path)
      {out, 0} = converge(dir, %{})
      assert git(~w(symbolic-ref --short HEAD), cd: path) == "main", out

      git(~w(commit --allow-empty --quiet -m mine), cd: path)
      mine = git(~w(rev-parse HEAD), cd: path)
      commit(dir, "README", "moved\n")
      {out, 0} = converge(dir, %{})
      assert git(~w(rev-parse HEAD), cd: path) == mine, out
      assert out =~ "holds commits the mirror's lacks", out
    end

    test "a failed setup is named, fails no converge, and runs again on the next", %{tmp_dir: dir} do
      seed_mirror(dir)

      {out, 0} = converge(dir, %{}, mix_fails: true)
      assert out =~ "the setup of the steward's checkout", out
      assert out =~ "compile refused: boom", out
      assert files(dir)["units/lagrange-steward.service"], out

      {out, 0} = converge(dir, %{})
      assert setups(dir) == 2, out

      {out, 0} = converge(dir, %{})
      assert setups(dir) == 2, out
    end

    test "a mirror without main leaves no checkout and is named", %{tmp_dir: dir} do
      {out, 0} = converge(dir, %{})

      refute File.exists?(checkout(dir))
      assert out =~ "holds no branch main", out
    end
  end

  describe "a converge under the tag of the role" do
    @main Path.join(LagrangeHost.package_roles(), "loop_host/tasks/main.yml")
    @apply "    apply:\n      tags: [loop_host]\n"

    # The role copied under `dir/roles` with a main.yml of the steward's lines of the shipped
    # one, its include with or without `apply:`, imported with `tags: [loop_host]`.
    defp tagged_converge(dir, apply?, tag \\ "loop_host") do
      role = Path.join(dir, "roles/loop_host")
      File.mkdir_p!(Path.dirname(role))
      File.cp_r!(Path.join(LagrangeHost.package_roles(), "loop_host"), role)

      [lines] =
        Regex.run(
          ~r/^- name: The steward's checkout alone.*?(?=^- name: The health pass)/ms,
          File.read!(@main)
        )

      assert lines =~ @apply
      lines = if apply?, do: lines, else: String.replace(lines, @apply, "", global: false)
      File.write!(Path.join(role, "tasks/main.yml"), lines)

      {vars, env} = steward_vars(dir, %{}, [])

      run_play(
        dir,
        Map.put(vars, "lagrange_steward_enabled", true),
        [%{"ansible.builtin.import_role" => %{"name" => "loop_host"}, "tags" => ["loop_host"]}],
        [{"ANSIBLE_ROLES_PATH", Path.dirname(role)} | env],
        ["--tags", tag]
      )
    end

    @tag scenario: "deployment/FR-445/S1"
    test "a steward whose tasks the tag selection skipped fails, naming its checkout and the tag",
         %{tmp_dir: dir} do
      seed_mirror(dir)

      {out, status} = tagged_converge(dir, false)

      assert status != 0, out
      refute File.exists?(checkout(dir))
      assert out =~ "the steward's checkout #{checkout(dir)} is missing", out
      assert out =~ "loop_host", out
    end

    @tag scenario: "deployment/FR-445/S2"
    test "a steward whose include carries the tag is cloned and passes", %{tmp_dir: dir} do
      mirror = seed_mirror(dir)

      {out, 0} = tagged_converge(dir, true)

      assert File.dir?(Path.join(checkout(dir), ".git")), out
      assert git(~w(remote get-url origin), cd: checkout(dir)) == mirror

      assert git(~w(rev-parse HEAD), cd: checkout(dir)) ==
               git(~w(rev-parse main), cd: Path.join(dir, "work"))
    end

    @tag scenario: "deployment/FR-12260/S2"
    test "a landing that changes no role runs the tasks of the checkout and no other of the steward",
         %{tmp_dir: dir} do
      seed_mirror(dir)

      {out, 0} = tagged_converge(dir, true, "steward_checkout")

      assert File.dir?(Path.join(checkout(dir), ".git")), out
      refute out =~ "The steward's policy", out
    end
  end

  describe "the checkouts of the other repositories the policy names" do
    @policy ~s([allow: [[id: "a", action: :rerun, repo: "lagrange", trigger: [row: "classified"]],
    [id: "b", action: :rerun, repo: "other", trigger: [row: "classified"]],
    [id: "c", action: :rerun, repo: "bare", trigger: [row: "classified"]]]]
    )

    # A bare `srv/git/other.git` with main, pushed from `other-work`, and an empty `srv/git/bare.git`.
    defp seed_other(dir) do
      work = Path.join(dir, "other-work")
      git(~w(init --bare --initial-branch=main #{Path.join(dir, "srv/git/other.git")}))
      git(~w(init --bare --initial-branch=main #{Path.join(dir, "srv/git/bare.git")}))
      git(~w(init --initial-branch=main #{work}))
      push_other(dir, "first\n")
    end

    defp push_other(dir, text) do
      work = Path.join(dir, "other-work")
      File.write!(Path.join(work, "README"), text)
      git(~w(add README), cd: work)
      git(~w(commit -m other), cd: work)
      git(~w(push #{Path.join(dir, "srv/git/other.git")} main), cd: work)
      git(~w(rev-parse HEAD), cd: work)
    end

    test "each one is cloned beside the checkout of the steward, fast-forwarded, never compiled, and a mirror without main is named",
         %{tmp_dir: dir} do
      seed_mirror(dir)
      head = seed_other(dir)
      other = Path.join(dir, "steward/other")

      {out, 0} = converge(dir, %{}, policy: @policy)

      assert git(~w(rev-parse HEAD), cd: other) == head, out
      assert git(~w(remote get-url origin), cd: other) == Path.join(dir, "srv/git/other.git")
      refute File.read!(Path.join(dir, "log")) =~ "in #{other}"
      refute File.exists?(Path.join(dir, "steward/bare"))
      assert out =~ "holds no branch main, so the steward's checkout #{dir}/steward/bare", out

      head = push_other(dir, "moved\n")
      {out, 0} = converge(dir, %{}, policy: @policy)
      assert git(~w(rev-parse HEAD), cd: other) == head, out
      assert git(~w(symbolic-ref --short HEAD), cd: other) == "main"
      refute File.read!(Path.join(dir, "log")) =~ "in #{other}"
    end
  end
end
