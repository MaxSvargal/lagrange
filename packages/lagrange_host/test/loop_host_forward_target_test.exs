# protects: an armed forward target's mirror admits only a push whose lagrange-forward option names a host its file lists, refuses any other naming the git primary, and a mirror without the file takes every push (deployment/FR-2043/S1, S2); a target arms when a listed forwarder first sends the option, and admits a push without it until then (deployment/FR-2047/S1)
defmodule LagrangeHost.LoopHostForwardTargetTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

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
end
