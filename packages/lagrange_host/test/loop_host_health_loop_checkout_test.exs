# protects: deployment/FR-2767, the health collector names each loop checkout off the branch its row gives or holding
# commits no ref of its mirror holds, and leaves a checkout on its branch at the mirror unnamed; the commits are
# walked again only when HEAD or a ref of the mirror moved
defmodule LagrangeHost.LoopHostHealthLoopCheckoutTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @collector Path.join(LagrangeHost.priv(), "ansible/roles/loop_host/files/lagrange-health-units")

  @stubs %{
    "getent" => ~S|#!/bin/sh
echo "$2:x:1000:1000:$2:$STUB_HOMES/$2:/bin/sh"
|,
    "systemctl" => "#!/bin/sh\nexit 0\n",
    "journalctl" => "#!/bin/sh\nexit 0\n",
    "id" => "#!/bin/sh\necho 1000\n",
    "runuser" => "#!/bin/sh\nshift 3\nexec \"$@\"\n",
    "git" =>
      "#!/bin/sh\necho \"$*\" >> \"$GIT_LOG\"\nexec #{System.find_executable("git")} \"$@\"\n"
  }

  defp git(args, dir) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end

  defp bin(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- @stubs do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    bin
  end

  defp checkout(dir, mirror, name) do
    path = Path.join(dir, "homes/gate/loops/#{name}")
    {_, 0} = System.cmd("git", ["clone", "-q", mirror, path])
    path
  end

  @tag scenario: ["deployment/FR-2767/S1", "deployment/FR-9365/S3"]
  test "a detached checkout and one holding a commit its mirror lacks are named, one on its branch is not",
       %{tmp_dir: dir} do
    seed = Path.join(dir, "seed")
    File.mkdir_p!(seed)
    git(~w(init -q -b main), seed)
    git(~w(-c user.name=t -c user.email=t@t commit -q --allow-empty -m one), seed)
    mirror = Path.join(dir, "mirror.git")
    {_, 0} = System.cmd("git", ["clone", "-q", "--bare", seed, mirror])

    resher = checkout(dir, mirror, "resher")
    git(~w(checkout -q --detach), resher)
    lagrange = checkout(dir, mirror, "lagrange")
    git(~w(-c user.name=t -c user.email=t@t commit -q --allow-empty -m hold), lagrange)
    clean = checkout(dir, mirror, "clean")

    {out, lines, 3} = collect(dir)
    assert "off #{resher} detached main" in lines, out
    assert "ahead #{lagrange} 1" in lines, out
    refute Enum.any?(lines, &String.contains?(&1, clean)), out
    assert length(lines) == 2, out

    assert {_out, ^lines, 0} = collect(dir)

    git(~w(push -q origin HEAD:refs/heads/held), lagrange)
    {out, lines, 1} = collect(dir)
    assert lines == ["off #{resher} detached main"], out
  end

  # One pass: its output, the checkout lines and how many commit walks it ran.
  defp collect(dir) do
    log = Path.join(dir, "git.log")
    File.write!(log, "")

    {out, 0} =
      System.cmd(@collector, [Path.join(dir, "units"), "gate"],
        env: [
          {"PATH", bin(dir) <> ":" <> System.get_env("PATH")},
          {"GIT_LOG", log},
          {"STUB_HOMES", Path.join(dir, "homes")},
          {"LAGRANGE_ID", Path.join(dir, "bin/id")},
          {"LAGRANGE_MIX_CONF", Path.join(dir, "no-mix.env")},
          {"LAGRANGE_LOOP_BRANCHES", "resher=main lagrange=main clean=main"}
        ],
        stderr_to_stdout: true
      )

    lines = dir |> Path.join("units/checkout-gate.txt") |> File.read!()
    walks = log |> File.read!() |> String.split("\n") |> Enum.count(&(&1 =~ "rev-list"))
    {out, String.split(lines, "\n", trim: true), walks}
  end
end
