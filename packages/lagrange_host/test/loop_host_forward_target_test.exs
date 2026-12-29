# protects: a mirror's forward runs one at a time per target, coalesces the pushes that find it running, ends each git
# call at its timeout as a refusal and counts the refusals in a row (deployment/FR-9178/S1, S2, S3); the health collector
# names a target past its refusal or time bound (deployment/FR-9180/S1, S2);
# an armed forward target's mirror admits only a push whose lagrange-forward option names a host its file lists, refuses any other naming the git primary, and a mirror without the file takes every push (deployment/FR-2043/S1, S2); a target arms when a listed forwarder first sends the option, and admits a push without it until then (deployment/FR-2047/S1)
defmodule LagrangeHost.LoopHostForwardTargetTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  import LagrangeHost.LoopHostCase, only: [play: 4, user: 0, group: 0]

  @hook Path.join(
          LagrangeHost.priv(),
          "ansible/roles/loop_host/files/lagrange-msgcheck-pre-receive"
        )
  @primary "dev1@10.0.0.1:/srv/git/lagrange.git"

  defp git(dir, args) do
    System.cmd("git", ["-c", "core.hooksPath=/dev/null" | args],
      cd: dir,
      stderr_to_stdout: true,
      env: [{"GIT_CONFIG_GLOBAL", "/dev/null"}]
    )
  end

  defp git!(dir, args) do
    {out, 0} = git(dir, args)
    String.trim(out)
  end

  defp mirror!(dir, name, target, armed \\ nil) do
    mirror = Path.join(dir, "#{name}.git")
    git!(dir, ["init", "-q", "--bare", "-b", "main", mirror])
    git!(mirror, ["config", "receive.advertisePushOptions", "true"])
    File.cp!(@hook, Path.join(mirror, "hooks/pre-receive"))
    File.chmod!(Path.join(mirror, "hooks/pre-receive"), 0o755)
    if target, do: File.write!(Path.join(mirror, "lagrange-forward-target"), target)
    if armed, do: File.write!(Path.join(mirror, "lagrange-forward-armed"), armed)
    mirror
  end

  defp commit!(work, file) do
    File.write!(Path.join(work, file), file <> "\n")
    git!(work, ["add", file])

    git!(work, [
      "-c",
      "user.name=T",
      "-c",
      "user.email=t@example.invalid",
      "commit",
      "-q",
      "-m",
      "Add #{file}"
    ])
  end

  setup %{tmp_dir: dir} do
    work = Path.join(dir, "work")
    git!(dir, ["init", "-q", "-b", "main", work])
    File.write!(Path.join(work, "a.txt"), "a\n")
    git!(work, ["add", "a.txt"])

    git!(work, [
      "-c",
      "user.name=T",
      "-c",
      "user.email=t@example.invalid",
      "commit",
      "-q",
      "-m",
      "Add a"
    ])

    {:ok, work: work}
  end

  defp push(work, mirror, options) do
    {out, status} =
      System.cmd(
        "git",
        ["push", "--porcelain"] ++ Enum.map(options, &"--push-option=#{&1}") ++ [mirror, "main"],
        cd: work,
        stderr_to_stdout: true,
        env: [{"GIT_CONFIG_GLOBAL", "/dev/null"}]
      )

    {out, status}
  end

  defp head(mirror), do: git(mirror, ["rev-parse", "-q", "--verify", "refs/heads/main"])

  @tag scenario: "deployment/FR-2043/S1"
  test "an armed target admits its listed forwarders and refuses every other push, naming the primary",
       %{tmp_dir: dir, work: work} do
    mirror = mirror!(dir, "target", "primary=#{@primary}\nfrom=dev\nfrom=loop2\n", "dev\n")

    for options <- [[], ["lagrange-forward=intruder"], ["other=dev"]] do
      assert {out, status} = push(work, mirror, options)
      assert status != 0, out
      assert out =~ "forward target" and out =~ @primary, out
      assert {_, 1} = head(mirror)
    end

    assert {out, 0} = push(work, mirror, ["lagrange-forward=loop2"])
    assert {sha, 0} = head(mirror)
    assert String.trim(sha) == git!(work, ["rev-parse", "HEAD"]), out
  end

  @tag scenario: "deployment/FR-2043/S1"
  test "an armed target refuses a claim ref without the option, and a head beside one, naming the primary",
       %{tmp_dir: dir, work: work} do
    mirror = mirror!(dir, "claims", "primary=#{@primary}\nfrom=dev\n", "dev\n")
    sha = git!(work, ["hash-object", "-w", "a.txt"])

    assert {out, status} = push_refs(work, mirror, ["#{sha}:refs/claims/a-change"])
    assert status != 0 and out =~ @primary, out
    assert {_, 1} = git(mirror, ["rev-parse", "-q", "--verify", "refs/claims/a-change"]), out

    assert {out, status} = push_refs(work, mirror, ["main", "#{sha}:refs/claims/b"])
    assert status != 0 and out =~ @primary, out
    assert {_, 1} = head(mirror)
    assert {_, 1} = git(mirror, ["rev-parse", "-q", "--verify", "refs/claims/b"])
  end

  defp push_refs(work, mirror, refspecs) do
    System.cmd("git", ["push", "--porcelain", mirror | refspecs],
      cd: work,
      stderr_to_stdout: true,
      env: [{"GIT_CONFIG_GLOBAL", "/dev/null"}]
    )
  end

  @tag scenario: "deployment/FR-2043/S2"
  test "a mirror without the target file takes a push with or without the option",
       %{tmp_dir: dir, work: work} do
    mirror = mirror!(dir, "primary", nil)

    assert {_, 0} = push(work, mirror, [])
    assert {_, 0} = head(mirror)

    File.write!(Path.join(work, "b.txt"), "b\n")
    git!(work, ["add", "b.txt"])

    git!(work, [
      "-c",
      "user.name=T",
      "-c",
      "user.email=t@example.invalid",
      "commit",
      "-q",
      "-m",
      "Add b"
    ])

    assert {_, 0} = push(work, mirror, ["lagrange-forward=dev"])
  end

  @tag scenario: "deployment/FR-2047/S1"
  test "a target admits a forward without the option until a listed forwarder has sent it",
       %{tmp_dir: dir, work: work} do
    rows = [
      {"an old primary, a new target", nil, [{[], :admitted, nil}, {[], :admitted, nil}]},
      {"a new primary, a new target", nil,
       [{["lagrange-forward=dev"], :admitted, "dev\n"}, {[], :refused, "dev\n"}]},
      {"a push from a non-primary once armed", "dev\n",
       [
         {["lagrange-forward=intruder"], :refused, "dev\n"},
         {["other=dev"], :refused, "dev\n"},
         {[], :refused, "dev\n"}
       ]},
      {"armed only by a host no longer listed", "gone\n", [{[], :admitted, "gone\n"}]}
    ]

    for {{label, armed, pushes}, row} <- Enum.with_index(rows) do
      mirror = mirror!(dir, "target#{row}", "primary=#{@primary}\nfrom=dev\n", armed)

      for {{options, result, armed_after}, step} <- Enum.with_index(pushes) do
        commit!(work, "r#{row}s#{step}.txt")
        {out, status} = push(work, mirror, options)
        {sha, _} = head(mirror)
        at = String.trim(sha) == git!(work, ["rev-parse", "HEAD"])

        case result do
          :admitted ->
            assert status == 0 and at, "#{label}, push #{step}: #{out}"
            if options == [], do: assert(out =~ "warning", "#{label}: #{out}")

          :refused ->
            assert status != 0 and not at and out =~ @primary, "#{label}, push #{step}: #{out}"
        end

        assert File.read(Path.join(mirror, "lagrange-forward-armed")) ==
                 if(armed_after, do: {:ok, armed_after}, else: {:error, :enoent}),
               "#{label}, push #{step}"
      end
    end
  end

  # The post-receive the role renders for one row forwarding to a local bare `target` (deployment/FR-9178).
  defp forwarding!(dir, target_hook) do
    target = Path.join(dir, "target.git")
    git!(dir, ["init", "-q", "--bare", "-b", "main", target])

    if target_hook do
      File.write!(Path.join(target, "hooks/pre-receive"), target_hook)
      File.chmod!(Path.join(target, "hooks/pre-receive"), 0o755)
    end

    key = Path.join(dir, "keys/forward")
    File.mkdir_p!(Path.dirname(key))
    File.write!(key, "not a key\n")

    vars = %{
      "lagrange_loop_group" => group(),
      "lagrange_loop_mirror_root" => Path.join(dir, "srv/git"),
      "lagrange_loop_mirror_owner" => user(),
      "lagrange_loop_key_owner" => user(),
      "lagrange_loop_mirror_root_group" => group(),
      "lagrange_loop_repos" => [
        %{
          "name" => "p",
          "branch" => "main",
          "forward" => target,
          "forward_key" => key,
          "forward_hold" => false
        }
      ],
      "lagrange_loop_check_hosts" => [],
      "lagrange_forward_timeout_s" => 2
    }

    assert {out, 0} = play(dir, vars, ~w(mirrors.yml), [])
    mirror = Path.join(dir, "srv/git/p.git")
    File.rm!(Path.join(mirror, "hooks/pre-receive"))
    %{out: out, mirror: mirror, target: target, id: cksum(target)}
  end

  defp cksum(url) do
    {id, 0} = System.cmd("sh", ["-c", ~S(printf '%s' "$1" | cksum | cut -d' ' -f1), "sh", url])
    String.trim(id)
  end

  defp forward!(work, mirror, refspecs, lock \\ nil) do
    cmd = ["git", "push", "-q", mirror | refspecs]
    {exe, args} = if lock, do: {"flock", [lock | cmd]}, else: {hd(cmd), tl(cmd)}

    System.cmd(exe, args,
      cd: work,
      stderr_to_stdout: true,
      env: [{"LAGRANGE_FORWARD_WAIT", "1"}, {"GIT_CONFIG_GLOBAL", "/dev/null"}]
    )
  end

  defp drain!(mirror) do
    System.cmd("sh", ["-c", "sh hooks/post-receive </dev/null"],
      cd: mirror,
      stderr_to_stdout: true,
      env: [{"LAGRANGE_FORWARD_WAIT", "1"}, {"GIT_DIR", "."}]
    )
  end

  defp ref(repo, name) do
    case git(repo, ["rev-parse", "-q", "--verify", name]) do
      {sha, 0} -> String.trim(sha)
      _ -> nil
    end
  end

  @tag :local_play
  @tag scenario: "deployment/FR-9178/S1"
  test "a push that finds a forward running leaves a mark, and the running one pushes it, deletions included",
       %{tmp_dir: dir, work: work} do
    f = forwarding!(dir, nil)
    lock = Path.join(f.mirror, "forward-lock-#{f.id}")
    mark = Path.join(f.mirror, "forward-pending-#{f.id}")

    rows = [
      {"a new main while a forward runs",
       fn -> commit!(work, "n1.txt") && ["main", "main:side"] end,
       %{"main" => :mirror, "side" => :mirror}},
      {"a deleted branch while a forward runs", fn -> [":side"] end, %{"side" => nil}}
    ]

    for {label, step, expect} <- rows do
      refspecs = step.()
      before = for name <- Map.keys(expect), into: %{}, do: {name, ref(f.target, name)}
      {out, status} = forward!(work, f.mirror, refspecs, lock)
      assert status == 0, "#{label}: #{out}"
      assert File.exists?(mark), label

      assert before == for(name <- Map.keys(expect), into: %{}, do: {name, ref(f.target, name)}),
             label

      {out, status} = drain!(f.mirror)
      assert status == 0, "#{label}: #{out}"
      refute File.exists?(mark), label

      for {name, want} <- expect do
        want = if want == :mirror, do: ref(f.mirror, name), else: want

        assert ref(f.target, name) == want,
               "#{label}, #{name}: " <> File.read!(Path.join(f.mirror, "forward.log"))
      end
    end
  end

  @tag :local_play
  @tag scenario: "deployment/FR-9178/S2"
  test "a forward the target does not answer ends at the timeout and is recorded as a refusal",
       %{tmp_dir: dir, work: work} do
    f = forwarding!(dir, "#!/bin/sh\nsleep 60\n")
    started = System.monotonic_time(:second)

    assert {out, 0} = forward!(work, f.mirror, ["main"])
    assert System.monotonic_time(:second) - started < 30, out

    sha = ref(f.mirror, "main")
    state = File.read!(Path.join(f.mirror, "forward.state"))
    assert state =~ ~r/^refs\/heads\/main\t#{sha}\trefused: timeout\t/m, state
    assert File.read!(Path.join(f.mirror, "forward.log")) =~ "timed out after 2 s"
    assert ["1", _since, url] = streak(f)
    assert url == f.target
    assert ref(f.target, "main") == nil
  end

  defp streak(f) do
    case File.read(Path.join(f.mirror, "forward-refused-#{f.id}")) do
      {:ok, text} -> String.split(text)
      {:error, :enoent} -> nil
    end
  end

  @tag :local_play
  @tag scenario: "deployment/FR-9178/S3"
  test "each refused forward adds to the streak and the first that lands clears it",
       %{tmp_dir: dir, work: work} do
    f = forwarding!(dir, "#!/bin/sh\necho refused >&2\nexit 1\n")
    hook = Path.join(f.target, "hooks/pre-receive")

    rows = [{"refused", "1"}, {"refused", "2"}, {"refused", "3"}, {"accepted", nil}]

    for {{result, count}, i} <- Enum.with_index(rows) do
      if result == "accepted", do: File.rm!(hook)
      commit!(work, "s#{i}.txt")
      {out, status} = forward!(work, f.mirror, ["main"])
      assert status == 0, out

      case count do
        nil -> assert streak(f) == nil and ref(f.target, "main") == ref(f.mirror, "main")
        n -> assert [^n, _since, _url] = streak(f)
      end
    end
  end

  @collector Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-health-units")

  defp collect!(dir, root) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- [
          {"systemctl", "#!/bin/sh\nexit 0\n"},
          {"journalctl", "#!/bin/sh\nexit 0\n"}
        ] do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    units = Path.join(dir, "units")

    {out, 0} =
      System.cmd(@collector, [units],
        env: [
          {"PATH", bin <> ":" <> System.get_env("PATH")},
          {"LAGRANGE_MIX_CONF", Path.join(dir, "no-mix.env")},
          {"LAGRANGE_MIRROR_ROOT", root},
          {"LAGRANGE_HEALTH_FORWARD_REFUSALS", "3"},
          {"LAGRANGE_HEALTH_FORWARD_BEHIND_S", "1800"}
        ],
        stderr_to_stdout: true
      )

    {File.read!(Path.join(units, "forward-host.txt")), out}
  end

  @tag scenario: "deployment/FR-9180/S1"
  test "the collector names a target refused three times in a row or refused for over the bound, no other",
       %{tmp_dir: dir} do
    root = Path.join(dir, "srv/git")
    url = "gate@10.0.0.2:/srv/git/resher.git"
    now = System.os_time(:second)

    rows = [
      {"one refusal just now", "1 #{now} #{url}", false},
      {"two refusals just now", "2 #{now} #{url}", false},
      {"the third refusal", "3 #{now} #{url}", true},
      {"one refusal an hour ago", "1 #{now - 3600} #{url}", true},
      {"an unreadable streak", "x #{now} #{url}", false}
    ]

    for {label, streak, named} <- rows do
      File.rm_rf!(root)
      File.mkdir_p!(Path.join(root, "resher.git"))
      File.write!(Path.join(root, "resher.git/forward-refused-123"), streak <> "\n")
      {text, out} = collect!(dir, root)
      [count, since, _] = String.split(streak)

      if named,
        do: assert(text == "resher #{count} #{since} #{url}\n", "#{label}: #{text} #{out}"),
        else: assert(text == "", "#{label}: #{text} #{out}")
    end
  end

  @tag scenario: "deployment/FR-9180/S2"
  test "a mirror whose forwards land leaves the collector's forward file empty", %{tmp_dir: dir} do
    root = Path.join(dir, "srv/git")
    File.mkdir_p!(Path.join(root, "lagrange.git"))
    assert {"", _} = collect!(dir, root)
  end
end
