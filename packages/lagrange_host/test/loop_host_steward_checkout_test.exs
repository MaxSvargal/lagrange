# protects: deployment/FR-441 an enabled steward whose checkout cannot be made or fetched fails the converge naming the checkout, the mirror and the branch, and its period reaches the host profile of the one account whose database it writes; deployment/FR-2207 the clone reads the mirror over the pack protocol, past a push quarantine it cannot open
# guards: loop_host tasks/steward_checkout.yml templates/host_profile.exs.j2
defmodule LagrangeHost.LoopHostStewardCheckoutTest do
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase,
    only: [play: 4, user: 0, group: 0, git: 1, git: 2, write_bins: 2]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  @loop_host Path.join(LagrangeHost.package_roles(), "loop_host")
  @render Path.join(LagrangeHost.priv(), "bin/render.sh")

  @bins %{
    "lagrange-as" => ~S|#!/bin/sh
shift 2
exec "$@"
|,
    "mix" => ~S|#!/bin/sh
if [ "$1" = compile ]; then mkdir -p "$MIX_BUILD_PATH"; fi
|
  }

  defp converge(dir, enabled) do
    for d <- ["sudoers.d", "units", "steward"], do: File.mkdir_p!(Path.join(dir, d))
    bin = write_bins(dir, @bins)

    play(
      dir,
      %{
        "lagrange_steward_enabled" => enabled,
        "lagrange_steward_create_account" => false,
        "lagrange_steward_file_owner" => user(),
        "lagrange_steward_etc" => Path.join(dir, "etc/lagrange"),
        "lagrange_steward_sudoers" => Path.join(dir, "sudoers.d/lagrange-steward"),
        "lagrange_steward_unit_dir" => Path.join(dir, "units"),
        "lagrange_steward_home" => Path.join(dir, "steward"),
        "lagrange_steward_checkout" => checkout(dir),
        "lagrange_steward_policy" => "[allow: []]\n",
        "lagrange_steward_env" => %{},
        "lagrange_production_hosts" => [],
        "lagrange_loop_owner" => %{"name" => "dev1"},
        "lagrange_review_log_dir" => Path.join(dir, "review-log"),
        "lagrange_review_log_group" => group(),
        "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
        "lagrange_loop_as" => Path.join(bin, "lagrange-as"),
        "lagrange_loop_mix_real" => Path.join(bin, "mix"),
        "lagrange_serve_rows" => []
      },
      ["steward.yml"],
      [{"STUB_LOG", Path.join(dir, "log")}]
    )
  end

  defp checkout(dir), do: Path.join(dir, "steward/lagrange")
  defp mirror(dir), do: Path.join(dir, "srv/git/lagrange.git")

  defp seed_mirror(dir) do
    work = Path.join(dir, "work")
    File.mkdir_p!(Path.dirname(mirror(dir)))
    git(~w(init --bare --initial-branch=main #{mirror(dir)}))
    git(~w(init --initial-branch=main #{work}))
    File.write!(Path.join(work, "mix.lock"), "%{}\n")
    git(~w(add mix.lock), cd: work)
    git(~w(commit -m lock), cd: work)
    git(~w(push #{mirror(dir)} main), cd: work)
  end

  defp profile(dir, name, vars) do
    dest = Path.join(dir, "#{name}.exs")

    vars =
      Map.merge(
        %{
          "lagrange_acct" => %{"name" => name, "lanes" => 2},
          "lagrange_acct_uid" => 1000,
          "lagrange_acct_claude" => [],
          "lagrange_loop_owner" => %{"name" => "lagrange"}
        },
        vars
      )

    {out, status} =
      System.cmd(
        @render,
        [
          Path.join(@loop_host, "templates/host_profile.exs.j2"),
          dest,
          "@" <> Path.join(@loop_host, "defaults/main.yml"),
          JSON.encode!(vars)
        ],
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    {terms, _} = Code.eval_file(dest)
    terms
  end

  @tag :local_play
  @tag scenario: "deployment/FR-441/S1"
  test "an enabled steward whose mirror lacks the branch fails the converge", %{tmp_dir: dir} do
    {out, status} = converge(dir, true)

    assert status != 0, out
    assert out =~ "holds no branch main", out
    assert out =~ mirror(dir)
    assert out =~ checkout(dir)
  end

  @tag :local_play
  @tag scenario: "deployment/FR-441/S2"
  test "an enabled steward whose fetch fails fails the converge", %{tmp_dir: dir} do
    seed_mirror(dir)
    {out, 0} = converge(dir, true)
    assert git(~w(symbolic-ref --short HEAD), cd: checkout(dir)) == "main", out

    gone = Path.join(dir, "srv/git/gone.git")
    git(~w(remote set-url origin #{gone}), cd: checkout(dir))

    {out, status} = converge(dir, true)
    assert status != 0, out
    assert out =~ "the fetch from the mirror failed", out
  end

  @tag :local_play
  @tag scenario: "deployment/FR-2207/S1"
  test "a mirror holding another account's push quarantine is still cloned", %{tmp_dir: dir} do
    seed_mirror(dir)
    quarantine = Path.join(mirror(dir), "objects/tmp_objdir-incoming-stale")
    File.mkdir_p!(quarantine)
    File.chmod!(quarantine, 0o000)

    try do
      {out, status} = converge(dir, true)

      assert status == 0, out
      assert git(~w(symbolic-ref --short HEAD), cd: checkout(dir)) == "main", out
      assert File.exists?(Path.join(checkout(dir), "mix.lock"))
    after
      File.chmod!(quarantine, 0o700)
    end
  end

  # The flags of each clone task, run here without a play: a host the role converged refuses local plays.
  @tag scenario: "deployment/FR-2207/S1"
  test "each steward clone task's flags clone past a quarantine a local clone cannot open",
       %{tmp_dir: dir} do
    seed_mirror(dir)
    quarantine = Path.join(mirror(dir), "objects/tmp_objdir-incoming-stale")
    File.mkdir_p!(quarantine)
    File.chmod!(quarantine, 0o000)

    clones =
      Path.join(@loop_host, "tasks/steward_checkout.yml")
      |> YamlElixir.read_from_file!()
      |> Enum.filter(&String.contains?(&1["name"], "cloned from"))

    assert length(clones) == 2

    try do
      {_out, status} =
        System.cmd("git", ~w(clone -q #{mirror(dir)} #{dir}/plain), stderr_to_stdout: true)

      assert status != 0

      for {task, i} <- Enum.with_index(clones) do
        argv = task["ansible.builtin.command"]["argv"]
        flags = Regex.scan(~r/'(--[a-z-]+)'/, argv) |> Enum.map(&List.last/1)
        assert "--no-local" in flags, task["name"]

        dest = Path.join(dir, "clone-#{i}")
        git(["clone" | flags] ++ ["main", mirror(dir), dest])
        assert File.exists?(Path.join(dest, "mix.lock"))
      end
    after
      File.chmod!(quarantine, 0o700)
    end
  end

  # On 18.12.2026 a killed git left HEAD.lock in the steward's checkout: for ten days it stood on an old commit
  # and its health pass wrote some 300 false alerts an hour. Run without a play, as the clone flags above.
  test "a lock a killed git left does not hold a checkout, a fresh one does", %{tmp_dir: dir} do
    seed_mirror(dir)
    defaults = YamlElixir.read_from_file!(Path.join(@loop_host, "defaults/main.yml"))

    repo =
      Path.join(@loop_host, "tasks/repo.yml")
      |> YamlElixir.read_from_file!()
      |> Enum.find(&String.contains?(&1["name"], "fetched and put on the row's branch"))

    scripts = [
      steward: defaults["lagrange_steward_ff_script"],
      account: Enum.at(repo["ansible.builtin.command"]["argv"], 5)
    ]

    clones =
      for {name, script} <- scripts do
        path = Path.join(dir, "locked-#{name}")
        git(~w(clone -q --no-local #{mirror(dir)} #{path}))
        lock = Path.join(path, ".git/HEAD.lock")
        File.touch!(lock)
        {path, lock, script}
      end

    work = Path.join(dir, "work")
    git(~w(commit --allow-empty -m second), cd: work)
    git(~w(push #{mirror(dir)} main), cd: work)
    want = git(~w(rev-parse HEAD), cd: work)

    for {path, lock, script} <- clones do
      move = fn ->
        System.cmd("sh", ["-c", script, "sh", path, "main"], stderr_to_stdout: true)
      end

      assert {"warn: " <> _, 0} = move.()
      assert File.exists?(lock)

      File.touch!(lock, System.os_time(:second) - 2 * 3600)
      assert {"moved\n", 0} = move.()
      assert git(~w(rev-parse HEAD), cd: path) == want
    end
  end

  @tag scenario: "deployment/FR-441/S3"
  test "the profile names the steward for the account whose database it writes only",
       %{tmp_dir: dir} do
    on = %{"lagrange_steward_enabled" => true, "lagrange_steward_every" => "5min"}

    assert profile(dir, "lagrange", on)[:steward] == [every_minutes: 5]
    refute Keyword.has_key?(profile(dir, "resher", on), :steward)
  end

  @tag scenario: "deployment/FR-441/S4"
  test "a disabled steward writes no steward entry", %{tmp_dir: dir} do
    off = %{"lagrange_steward_enabled" => false, "lagrange_steward_every" => "5min"}

    refute Keyword.has_key?(profile(dir, "lagrange", off), :steward)
    refute Keyword.has_key?(profile(dir, "resher", off), :steward)
  end

  @tag :local_play
  @tag scenario: "deployment/FR-441/S4"
  test "a disabled steward without a checkout does not fail the converge", %{tmp_dir: dir} do
    {out, status} = converge(dir, false)

    assert status == 0, out
    refute File.exists?(Path.join(checkout(dir), ".git"))
  end
end
