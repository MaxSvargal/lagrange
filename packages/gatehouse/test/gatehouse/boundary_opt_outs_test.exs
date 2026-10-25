defmodule Gatehouse.BoundaryOptOutsTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Gatehouse.BoundaryOptOuts

  @moduletag :tmp_dir

  defp tree(dir, files) do
    File.write!(
      Path.join(dir, ".gatehouse.exs"),
      ~s([boundary: [baseline: "baselines/opt_outs.tsv", apps: "apps/*"]])
    )

    for app <- ~w(web core) do
      File.mkdir_p!(Path.join(dir, "apps/#{app}"))
      File.write!(Path.join(dir, "apps/#{app}/mix.exs"), "")
    end

    for {path, text} <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), text)
    end

    dir
  end

  @kept """
  defmodule Web.Kept do
    use Boundary, top_level?: true, check: [in: false, out: false]
  end
  """

  @fresh """
  defmodule Web.Fresh do
    use Boundary,
      top_level?: true,
      check: [in: false, out: false]
  end
  """

  test "a module gaining an opt-out is reported, naming it and the row", %{tmp_dir: dir} do
    root =
      tree(dir, %{"apps/web/lib/web/kept.ex" => @kept, "apps/web/lib/web/fresh.ex" => @fresh})

    opt_outs = BoundaryOptOuts.measure(root)
    previous = BoundaryOptOuts.scan("apps/web/lib/web/kept.ex", @kept)
    baseline = BoundaryOptOuts.read("web\t1\n")
    counts = BoundaryOptOuts.counts(root, opt_outs)

    assert counts == %{"web" => 2, "core" => 0}

    assert {:error, report} =
             BoundaryOptOuts.verdict(baseline, opt_outs, previous, counts, "baselines/x.tsv")

    assert report =~ "baselines/x.tsv\tweb\t1"
    assert report =~ "Web.Fresh"
    refute report =~ "Web.Kept"

    assert {:ok, _report} = BoundaryOptOuts.verdict(%{"web" => 2}, opt_outs, previous, counts)
  end

  test "writing after an opt-out is removed lowers its row and raises none", %{tmp_dir: dir} do
    root = tree(dir, %{"apps/web/lib/web/kept.ex" => @kept})
    counts = BoundaryOptOuts.counts(root, BoundaryOptOuts.measure(root))

    written =
      %{"web" => 2, "core" => 0}
      |> BoundaryOptOuts.lowered(Map.put(counts, "core", 3))
      |> BoundaryOptOuts.render()
      |> BoundaryOptOuts.read()

    assert written == %{"web" => 1, "core" => 0}
  end

  test "a single project is one app, named by its directory", %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "lib"))
    File.write!(Path.join(dir, "lib/kept.ex"), @kept)

    assert BoundaryOptOuts.app_dirs(dir) == ["."]
    assert [{".", "Web.Kept", "lib/kept.ex"}] = BoundaryOptOuts.measure(dir)
  end

  test "the committed tree is measured at a ref, and --write lowers the file", %{tmp_dir: dir} do
    root = tree(dir, %{"apps/web/lib/web/kept.ex" => @kept})
    File.mkdir_p!(Path.join(root, "baselines"))
    File.write!(Path.join(root, "baselines/opt_outs.tsv"), "web\t3\ncore\t0\n")

    for args <- [["init", "-q"], ["add", "-A"]], do: {_, 0} = System.cmd("git", args, cd: root)

    {_, 0} =
      System.cmd(
        "git",
        ~w(-c user.name=t -c user.email=t@t commit -q -m tree),
        cd: root
      )

    assert [{"web", "Web.Kept", "apps/web/lib/web/kept.ex"}] =
             BoundaryOptOuts.measure_at(root, "HEAD")

    assert capture_io(fn -> BoundaryOptOuts.main([], root) end) =~
             "boundary opt-outs: 1, none over baselines/opt_outs.tsv"

    capture_io(fn -> BoundaryOptOuts.main(["--write"], root) end)
    assert root |> Path.join("baselines/opt_outs.tsv") |> File.read!() =~ "web\t1\n"
  end

  @wrapped """
  defmodule Web.Wrapped do
    use Wrap.Domain,
      ash: [otp_app: :web],
      boundary: [check: [in: false, out: false]]
  end
  """

  test "a macro that wraps the boundary options counts when `uses:` names it", %{tmp_dir: dir} do
    File.write!(
      Path.join(dir, ".gatehouse.exs"),
      ~s([boundary: [apps: "apps/*", uses: ["Boundary", "Wrap.Domain"]]])
    )

    File.mkdir_p!(Path.join(dir, "apps/web/lib"))
    File.write!(Path.join(dir, "apps/web/mix.exs"), "")
    File.write!(Path.join(dir, "apps/web/lib/wrapped.ex"), @wrapped)

    assert [{"web", "Web.Wrapped", _}] = BoundaryOptOuts.measure(dir)
    assert BoundaryOptOuts.scan("apps/web/lib/wrapped.ex", @wrapped) == []
  end
end
