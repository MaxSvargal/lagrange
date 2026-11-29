# protects: coding-loop/FR-366/S2 the loop_host role gives the steward its own account's
# files (policy, environment, sudoers lines for staging rows, service and timer) and none
# of them names a production host or key; an environment that would is refused. It also
# guards the checkout the steward's service names as its WorkingDirectory: a clone of the
# mirror's main owned by the steward, kept on main by each converge, its dependencies
# fetched and compiled as the steward once per mix.lock and HEAD, a failed setup recorded
# without failing the converge, and a second converge that changes nothing.
defmodule LagrangeHost.LoopHostStewardTest do
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [play: 4, user: 0, git: 1, git: 2, write_bins: 2]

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
exit 0
|
  }

  defp converge(dir, env, opts \\ []) do
    for d <- ["sudoers.d", "units", "steward"], do: File.mkdir_p!(Path.join(dir, d))
    bin = write_bins(dir, @bins)
    fail = Path.join(dir, "mix_fails")
    if opts[:mix_fails], do: File.touch!(fail), else: File.rm(fail)

    play(
      dir,
      %{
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
        "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
        "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
        "lagrange_serve_rows" => [
          %{"name" => "product-staging", "staging" => true},
          %{"name" => "product", "staging" => false}
        ]
      },
      ["steward.yml"],
      [{"STUB_LOG", Path.join(dir, "log")}, {"STUB_MIX_FAIL", fail}]
    )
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

  @tag scenario: "coding-loop/FR-366/S2"
  test "the steward's environment and files name no production host or key", %{tmp_dir: dir} do
    {out, 0} = converge(dir, %{"LAGRANGE_MIRROR" => "/srv/git/lagrange.git"})
    files = files(dir)

    assert Map.keys(files) |> Enum.sort() == [
             "etc/lagrange/steward.env",
             "etc/lagrange/steward.exs",
             "sudoers.d/lagrange-steward",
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

  describe "the steward's checkout" do
    test "the checkout the service's WorkingDirectory names is a clone of the mirror's main, compiled once, and a second converge changes nothing",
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

    test "each one is cloned beside the steward's checkout, fast-forwarded, never compiled, and a mirror without main is named",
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
