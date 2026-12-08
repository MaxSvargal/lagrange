defmodule LagrangeHost.CiVolumesTest do
  @moduledoc """
  What a CI build writes lives on a volume of fixed size (`deployment/FR-2231`): the volumes the
  `ci` role defaults name, and `lagrange-ci-volume`, which parks a directory before the mount and
  fills the volume from it after.
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @render Path.join(LagrangeHost.priv(), "bin/render.sh")
  @roles LagrangeHost.package_roles()
  @helper Path.join(@roles, "ci/files/lagrange-ci-volume")

  describe "deployment/FR-2231/S1" do
    @describetag scenario: "deployment/FR-2231/S1"

    test "the build checkout and the build account's builds directory are volumes", ctx do
      rows =
        ctx
        |> expression(
          "{% for v in lagrange_ci_volumes %}{{ v.root }} {{ v.size_gb }} {{ v.owner }}\n{% endfor %}"
        )
        |> String.split("\n", trim: true)

      assert rows == [
               "/opt/demo/build 10 demo-ci",
               "/home/demo-ci/builds 10 demo-ci"
             ]
    end

    test "the volume size follows lagrange_ci_volume_gb", ctx do
      assert ctx
             |> expression("{{ lagrange_ci_volumes | map(attribute='size_gb') | join(' ') }}", [
               "lagrange_ci_volume_gb=4"
             ]) == "4 4"
    end
  end

  describe "deployment/FR-2231/S2" do
    @describetag scenario: "deployment/FR-2231/S2"

    test "existing entries move onto the volume and a second run changes nothing", ctx do
      dir = Path.join(ctx.tmp_dir, "build")
      File.mkdir_p!(Path.join(dir, "repo/.git"))
      File.write!(Path.join(dir, "repo/.git/pack"), "pack")
      File.write!(Path.join(dir, ".hidden"), "h")

      assert {out, 0} = run(ctx, "park", dir)
      assert out =~ "parked #{dir}"
      refute File.exists?(dir)
      assert File.exists?(dir <> ".parked/.hidden")

      mount(ctx, dir)
      assert {out, 0} = run(ctx, "fill", dir)
      assert out =~ "filled #{dir}"
      assert File.read!(Path.join(dir, ".hidden")) == "h"
      assert File.read!(Path.join(dir, "repo/.git/pack")) == "pack"
      refute File.exists?(dir <> ".parked")

      assert {"", 0} = run(ctx, "park", dir)
      assert {"", 0} = run(ctx, "fill", dir)
    end

    test "an empty or missing directory is not parked", ctx do
      empty = Path.join(ctx.tmp_dir, "empty")
      File.mkdir_p!(empty)

      assert {"", 0} = run(ctx, "park", empty)
      assert File.dir?(empty)
      assert {"", 0} = run(ctx, "park", Path.join(ctx.tmp_dir, "missing"))
    end
  end

  describe "deployment/FR-2231/S3" do
    @describetag scenario: "deployment/FR-2231/S3"

    test "an entry that cannot move stops the fill and stays parked", ctx do
      dir = Path.join(ctx.tmp_dir, "build")
      File.mkdir_p!(dir)
      File.write!(Path.join(dir, "a"), "a")
      File.write!(Path.join(dir, "big"), "b")

      assert {_, 0} = run(ctx, "park", dir)
      mount(ctx, dir)

      File.write!(
        Path.join(ctx.tmp_dir, "bin/mv"),
        "#!/bin/sh\nfor a; do [ \"${a##*/}\" = big ] && { echo 'No space left on device' >&2; exit 1; }; done\nexec /bin/mv \"$@\"\n"
      )

      File.chmod!(Path.join(ctx.tmp_dir, "bin/mv"), 0o755)

      assert {out, status} = run(ctx, "fill", dir)
      assert status != 0
      assert out =~ "big", out
      assert File.exists?(Path.join(dir, "a"))
      assert File.exists?(dir <> ".parked/big")
      refute File.exists?(Path.join(dir, "big"))
    end
  end

  defp mount(ctx, dir) do
    File.mkdir_p!(dir)
    File.write!(Path.join(ctx.tmp_dir, "mounted"), dir <> "\n", [:append])
  end

  defp run(ctx, verb, dir) do
    bin = Path.join(ctx.tmp_dir, "bin")
    File.mkdir_p!(bin)

    File.write!(
      Path.join(bin, "mountpoint"),
      "#!/bin/sh\ngrep -qxF -- \"$2\" \"$STUB_MOUNTED\" 2>/dev/null\n"
    )

    File.chmod!(Path.join(bin, "mountpoint"), 0o755)
    File.touch!(Path.join(ctx.tmp_dir, "mounted"))

    System.cmd(@helper, [verb, dir],
      stderr_to_stdout: true,
      env: [
        {"PATH", bin <> ":" <> System.get_env("PATH")},
        {"STUB_MOUNTED", Path.join(ctx.tmp_dir, "mounted")}
      ]
    )
  end

  defp expression(ctx, text, vars \\ []) do
    File.write!(Path.join(ctx.tmp_dir, "expr.j2"), text)
    dest = Path.join(ctx.tmp_dir, "expr.out")

    defaults =
      for r <- ~w(accounts storage ci), do: "@#{@roles}/#{r}/defaults/main.yml"

    known = [
      "lagrange_product=demo",
      ~s({"lagrange_product_accounts": {"build": {"name": "demo-ci", "home": "/home/demo-ci"}, "cutover": {"name": "demo-deploy", "home": "/home/demo-deploy"}, "serve": {"name": "demo", "home": "/home/demo"}}})
    ]

    {out, status} =
      System.cmd(
        @render,
        [Path.join(ctx.tmp_dir, "expr.j2"), dest] ++ defaults ++ known ++ vars,
        env: [{"LAGRANGE_PRODUCT", nil}],
        stderr_to_stdout: true
      )

    assert status == 0, out
    File.read!(dest)
  end
end
