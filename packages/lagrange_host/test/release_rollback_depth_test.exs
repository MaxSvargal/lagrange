defmodule LagrangeHost.ReleaseRollbackDepthTest do
  @moduledoc "`release.sh` keeps two rollback targets (`deployment/FR-428`)."
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @release Path.expand("../priv/bin/release.sh", __DIR__)
  @a String.duplicate("a", 40)
  @b String.duplicate("b", 40)
  @c String.duplicate("c", 40)
  @d String.duplicate("d", 40)
  @e String.duplicate("e", 40)

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    deployed = Path.join(dir, "opt/deployed")
    File.mkdir_p!(bin)
    File.write!(Path.join(dir, "none.env"), "")

    for sha <- [@a, @b, @c] do
      File.mkdir_p!(Path.join(deployed, sha))
      File.write!(Path.join([deployed, sha, "COMMIT"]), sha)
    end

    File.write!(Path.join(bin, "systemctl"), "#!/bin/sh\nexit 0\n")
    File.write!(Path.join(bin, "health"), "#!/bin/sh\nexit 0\n")
    Enum.each(["systemctl", "health"], &File.chmod!(Path.join(bin, &1), 0o755))

    File.ln_s!(@a, Path.join(deployed, "current"))
    File.ln_s!(@a, Path.join(deployed, "slot-a"))

    {:ok, dir: dir, bin: bin, deployed: deployed}
  end

  defp run(ctx, args, env \\ []) do
    System.cmd(@release, args,
      env:
        [
          {"LAGRANGE_ROOT", Path.join(ctx.dir, "opt")},
          {"LAGRANGE_RELEASE", "acme"},
          {"LAGRANGE_PRODUCT_ENV", Path.join(ctx.dir, "none.env")},
          {"LAGRANGE_SYSTEMCTL", Path.join(ctx.bin, "systemctl")},
          {"LAGRANGE_SLOT_HEALTH", Path.join(ctx.bin, "health")},
          {"LAGRANGE_EDGE_SETTLE", "0"},
          {"LAGRANGE_DEPLOY_MARKER", Path.join(ctx.dir, "marker")},
          {"LAGRANGE_DEPLOY_OUTCOME", Path.join(ctx.dir, "outcome")}
        ] ++ env,
      stderr_to_stdout: true
    )
  end

  defp deploy(ctx, sha, env \\ [{"LAGRANGE_KEEP_RELEASES", "5"}]) do
    {digest, 0} = run(ctx, ["digest", Path.join(ctx.deployed, sha)])
    run(ctx, ["activate", sha, String.trim(digest)], env)
  end

  defp link(ctx, name) do
    case File.read_link(Path.join(ctx.deployed, name)) do
      {:ok, sha} -> sha
      {:error, _} -> nil
    end
  end

  defp links(ctx), do: Enum.map(["current", "previous", "previous-2"], &link(ctx, &1))

  describe "deployment/FR-428/S1" do
    @describetag scenario: "deployment/FR-428/S1"

    test "two deploys keep both releases before them, and prune leaves them", ctx do
      assert {_, 0} = deploy(ctx, @b)
      assert links(ctx) == [@b, @a, nil]

      assert {_, 0} = deploy(ctx, @c)
      assert links(ctx) == [@c, @b, @a]

      assert {_, 0} = run(ctx, ["prune"], [{"LAGRANGE_KEEP_RELEASES", "0"}])
      assert Enum.all?([@a, @b, @c], &File.dir?(Path.join(ctx.deployed, &1)))
    end
  end

  describe "prune" do
    test "a deploy removes the deployed and staged releases no link names", ctx do
      for sha <- [@c, @d, @e] do
        File.mkdir_p!(Path.join(ctx.deployed, sha))
        File.mkdir_p!(Path.join([ctx.dir, "opt", "releases", sha]))
      end

      assert {_, 0} = deploy(ctx, @b, [])
      assert {_, 0} = run(ctx, ["prune"])

      assert ctx.deployed |> File.ls!() |> Enum.filter(&(String.length(&1) == 40)) |> Enum.sort() ==
               [@a, @b]

      assert [] == File.ls!(Path.join([ctx.dir, "opt", "releases"]))
    end
  end

  describe "deployment/FR-428/S2" do
    @describetag scenario: "deployment/FR-428/S2"

    test "two rollbacks reach the release two deploys back, and a third is refused", ctx do
      assert {_, 0} = deploy(ctx, @b)
      assert {_, 0} = deploy(ctx, @c)

      assert {_, 0} = run(ctx, ["rollback"])
      assert links(ctx) == [@b, @a, nil]

      assert {_, 0} = run(ctx, ["rollback"])
      assert links(ctx) == [@a, nil, nil]

      assert {out, 1} = run(ctx, ["rollback"])
      assert out =~ "no previous release recorded"
    end
  end
end
