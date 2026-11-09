# protects: lagrange-green proves the tip of main since green when green is its ancestor, whole when there is no green or the last whole proof failed, and whole when the nightly request asks, recording each whole verdict in lagrange-green-full (deployment/FR-295/S1 to S4)
defmodule LagrangeHost.LoopHostGreenSinceTest do
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  @green Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-green")

  @helper ~S"""
  #!/bin/sh
  if [ "$1" = main ]; then shift; echo "$*" >> "$STUB_PROVED"; exit 0; fi
  [ -e "$STUB_FAIL" ] && { echo "prepush $2 failed with 1; log /x/log"; exit 1; }
  exit 0
  """

  defp git(args, opts \\ []) do
    {out, 0} =
      System.cmd("git", args,
        stderr_to_stdout: true,
        cd: opts[:cd] || ".",
        env: [
          {"GIT_CONFIG_GLOBAL", "/dev/null"},
          {"GIT_CONFIG_SYSTEM", "/dev/null"},
          {"GIT_AUTHOR_NAME", "t"},
          {"GIT_AUTHOR_EMAIL", "t@t"},
          {"GIT_COMMITTER_NAME", "t"},
          {"GIT_COMMITTER_EMAIL", "t@t"}
        ]
      )

    String.trim(out)
  end

  setup %{tmp_dir: dir} do
    mirror = Path.join(dir, "demo.git")
    work = Path.join(dir, "work")
    git(~w(init -q --bare --initial-branch=main #{mirror}))
    git(~w(init -q --initial-branch=main #{work}))

    shas =
      for n <- 1..2 do
        File.write!(Path.join(work, "f"), "#{n}\n")
        git(~w(add f), cd: work)
        git(~w(commit -qm c#{n}), cd: work)
        git(~w(rev-parse HEAD), cd: work)
      end

    git(~w(push -q #{mirror} main), cd: work)
    helper = Path.join(dir, "helper")
    File.write!(helper, @helper)
    File.chmod!(helper, 0o755)
    [first, second] = shas
    %{mirror: mirror, helper: helper, first: first, second: second}
  end

  defp prove(%{tmp_dir: dir, mirror: mirror, helper: helper, second: second}) do
    System.cmd(@green, [mirror, second, helper],
      stderr_to_stdout: true,
      env: [
        {"STUB_PROVED", Path.join(dir, "proved")},
        {"STUB_FAIL", Path.join(dir, "fail")}
      ]
    )
  end

  defp proved(dir) do
    case File.read(Path.join(dir, "proved")) do
      {:ok, text} -> String.split(text, "\n", trim: true)
      {:error, _} -> []
    end
  end

  defp green(mirror), do: git(~w(--git-dir #{mirror} rev-parse -q --verify refs/heads/green))
  defp set_green(mirror, sha), do: git(~w(--git-dir #{mirror} update-ref refs/heads/green #{sha}))
  defp full(mirror), do: Path.join(mirror, "lagrange-green-full")
  defp asked(mirror), do: Path.join(mirror, "lagrange-green-full-request")
  defp marker(mirror), do: Path.join(mirror, "lagrange-green-failed")

  @tag scenario: "deployment/FR-295/S1"
  test "S1 a tip green is an ancestor of is proved since green, and no whole verdict is written",
       %{tmp_dir: dir, mirror: mirror, first: first, second: second} = ctx do
    set_green(mirror, first)

    assert {_, 0} = prove(ctx)

    assert proved(dir) == ["#{second} #{first}"]
    assert green(mirror) == second
    refute File.exists?(full(mirror))
  end

  @tag scenario: "deployment/FR-295/S2"
  test "S2 without green the tip is proved whole and the verdict recorded",
       %{tmp_dir: dir, mirror: mirror, second: second} = ctx do
    assert {_, 0} = prove(ctx)

    assert proved(dir) == [second]
    assert File.read!(full(mirror)) == "#{second}\tpassed\n"
    assert green(mirror) == second
  end

  @tag scenario: "deployment/FR-295/S3"
  test "S3 the nightly request proves a tip green covers whole and is consumed",
       %{tmp_dir: dir, mirror: mirror, second: second} = ctx do
    set_green(mirror, second)
    File.write!(asked(mirror), "whole\n")

    assert {_, 0} = prove(ctx)

    assert proved(dir) == [second]
    assert File.read!(full(mirror)) == "#{second}\tpassed\n"
    refute File.exists?(asked(mirror))
    assert green(mirror) == second
  end

  @tag scenario: "deployment/FR-295/S3"
  test "S3 the nightly request for a tip with a whole verdict proves nothing",
       %{tmp_dir: dir, mirror: mirror, second: second} = ctx do
    set_green(mirror, second)
    File.write!(full(mirror), "#{second}\tpassed\n")
    File.write!(asked(mirror), "whole\n")

    assert {_, 0} = prove(ctx)

    assert proved(dir) == []
    refute File.exists?(asked(mirror))
  end

  @tag scenario: "deployment/FR-295/S4"
  test "S4 a failed whole proof marks main red, and the next proof is whole again",
       %{tmp_dir: dir, mirror: mirror, first: first, second: second} = ctx do
    set_green(mirror, first)
    File.write!(asked(mirror), "whole\n")
    git(~w(--git-dir #{mirror} update-ref refs/heads/main #{first}))
    File.touch!(Path.join(dir, "fail"))

    assert {_, 1} = prove(ctx)

    assert File.read!(full(mirror)) == "#{first}\tfailed /x/log\n"
    assert File.read!(marker(mirror)) == "#{first}\t/x/log\n"
    assert green(mirror) == first

    File.rm!(Path.join(dir, "fail"))
    git(~w(--git-dir #{mirror} update-ref refs/heads/main #{second}))

    assert {_, 0} = prove(ctx)

    assert proved(dir) == [first, second]
    assert File.read!(full(mirror)) == "#{second}\tpassed\n"
    assert green(mirror) == second
    refute File.exists?(marker(mirror))
  end
end
