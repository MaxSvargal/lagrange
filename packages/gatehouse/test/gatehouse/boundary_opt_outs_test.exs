defmodule Gatehouse.BoundaryOptOutsTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureIO

  alias Gatehouse.BoundaryOptOuts

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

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
    previous = BoundaryOptOuts.scan("apps/web/lib/web/kept.ex", @kept, ["Boundary"])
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
    core = String.replace(@kept, "Web.Kept", "Core.Kept")
    root = tree(dir, %{"apps/web/lib/web/kept.ex" => @kept, "apps/core/lib/core/kept.ex" => core})
    path = Path.join(root, "baselines/opt_outs.tsv")
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, BoundaryOptOuts.render(%{"web" => 2, "core" => 0}))

    capture_io(fn -> BoundaryOptOuts.main(["--write"], root) end)

    assert BoundaryOptOuts.read(File.read!(path)) == %{"web" => 1, "core" => 0}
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

    for args <- [["init", "-b", "main", "-q"], ["add", "-A"]],
        do: {_, 0} = System.cmd("git", args, cd: root)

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

  @tag scenario: "testing/FR-930/S1"
  test "a row for an app that is gone fails, and --write drops it keeping the others' notes",
       %{tmp_dir: dir} do
    root = tree(dir, %{"apps/web/lib/web/kept.ex" => @kept})
    File.mkdir_p!(Path.join(root, "baselines"))

    File.write!(
      Path.join(root, "baselines/opt_outs.tsv"),
      "web\t3  # owner: @ana until: 2027-01-01\ncore\t0\ngone\t2\n"
    )

    for args <- [["init", "-b", "main", "-q"], ["add", "-A"]],
        do: {_, 0} = System.cmd("git", args, cd: root)

    {_, 0} = System.cmd("git", ~w(-c user.name=t -c user.email=t@t commit -q -m tree), cd: root)

    assert BoundaryOptOuts.read(File.read!(Path.join(root, "baselines/opt_outs.tsv"))) ==
             %{"web" => 3, "core" => 0, "gone" => 2}

    error = assert_raise Mix.Error, fn -> capture_io(fn -> BoundaryOptOuts.main([], root) end) end
    assert error.message =~ "gone is no app under apps/*"

    capture_io(fn -> BoundaryOptOuts.main(["--write"], root) end)

    assert File.read!(Path.join(root, "baselines/opt_outs.tsv")) ==
             "web\t1  # owner: @ana until: 2027-01-01\ncore\t0\n"

    assert capture_io(fn -> BoundaryOptOuts.main([], root) end) =~ "none over"
  end

  @wrapped """
  defmodule Web.Wrapped do
    use Wrap.Domain,
      ash: [otp_app: :web],
      boundary: [check: [in: false, out: false]]
  end
  """

  @documented ~S'''
  defmodule Web.Documented do
    @moduledoc """
    Shown in the docs:

        defmodule Other do
        end
    """
    use Boundary, top_level?: true, check: [in: false, out: false]
  end
  '''

  @tag scenario: "verification/FR-091/S2"
  test "a defmodule shown in a moduledoc is not the enclosing module" do
    assert [{".", "Web.Documented", "lib/documented.ex"}] =
             BoundaryOptOuts.scan("lib/documented.ex", @documented, ["Boundary"])
  end

  @tag scenario: "verification/FR-091/S3"
  test "dev and test/support are scanned beside lib", %{tmp_dir: dir} do
    root =
      tree(dir, %{
        "apps/web/lib/web/kept.ex" => @kept,
        "apps/web/dev/fake.ex" => String.replace(@kept, "Web.Kept", "Web.Fake"),
        "apps/web/test/support/helper.ex" => String.replace(@kept, "Web.Kept", "Web.Helper"),
        "apps/web/test/promoted/some_change/support/case.ex" =>
          String.replace(@kept, "Web.Kept", "Web.Promoted"),
        "apps/web/test/other_test.exs" => String.replace(@kept, "Web.Kept", "Web.NotScanned")
      })

    for args <- [["init", "-b", "main", "-q"], ["add", "-A"]],
        do: {_, 0} = System.cmd("git", args, cd: root)

    {_, 0} = System.cmd("git", ~w(-c user.name=t -c user.email=t@t commit -q -m tree), cd: root)

    expected = ["Web.Fake", "Web.Helper", "Web.Kept", "Web.Promoted"]

    assert root |> BoundaryOptOuts.measure() |> Enum.map(&elem(&1, 1)) |> Enum.sort() == expected

    assert root
           |> BoundaryOptOuts.measure_at("HEAD")
           |> Enum.map(&elem(&1, 1))
           |> Enum.sort() == expected

    assert BoundaryOptOuts.counts(root, BoundaryOptOuts.measure(root)) == %{
             "web" => 4,
             "core" => 0
           }
  end

  test "a package's test_kit is scanned, counted under its app", %{tmp_dir: dir} do
    root =
      tree(dir, %{
        "apps/web/test_kit/web/kit_case.ex" => String.replace(@kept, "Web.Kept", "Web.KitCase")
      })

    assert [{"web", "Web.KitCase", "apps/web/test_kit/web/kit_case.ex"}] =
             BoundaryOptOuts.measure(root)
  end

  @tag scenario: "verification/FR-091/S1"
  test "a macro that wraps the boundary options counts when `uses:` names it", %{tmp_dir: dir} do
    File.write!(
      Path.join(dir, ".gatehouse.exs"),
      ~s([boundary: [apps: "apps/*", uses: ["Boundary", "Wrap.Domain"]]])
    )

    File.mkdir_p!(Path.join(dir, "apps/web/lib"))
    File.write!(Path.join(dir, "apps/web/mix.exs"), "")
    File.write!(Path.join(dir, "apps/web/lib/wrapped.ex"), @wrapped)

    assert [{"web", "Web.Wrapped", _}] = BoundaryOptOuts.measure(dir)

    assert [{"web", "Web.Wrapped", _}] =
             BoundaryOptOuts.scan("apps/web/lib/wrapped.ex", @wrapped, ["Wrap.Domain"])
  end
end

defmodule Gatehouse.BoundaryOptOutsSettingsTest do
  use ExUnit.Case, async: true

  alias Gatehouse.BoundaryOptOuts

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @wrapped """
  defmodule Web.Wrapped do
    use Wrap.Domain,
      boundary: [check: [in: false, out: false]]
  end
  """

  @tag scenario: "verification/FR-091/S1"
  test "scan takes `uses:` from the project's settings unless passed", %{tmp_dir: dir} do
    File.write!(
      Path.join(dir, ".gatehouse.exs"),
      ~s([boundary: [uses: ["Boundary", "Wrap.Domain"]]])
    )

    Gatehouse.Config.put_scoped(:root, dir)

    assert [{".", "Web.Wrapped", "lib/wrapped.ex"}] =
             BoundaryOptOuts.scan("lib/wrapped.ex", @wrapped)

    assert BoundaryOptOuts.scan("lib/wrapped.ex", @wrapped, ["Boundary"]) == []
  end
end
