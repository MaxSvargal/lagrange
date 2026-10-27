defmodule Axonn.BoundaryOptOutsTest do
  @moduledoc "The boundary opt-out baseline only falls (`verification/FR-057`)."
  use ExUnit.Case, async: true

  alias Gatehouse.BoundaryOptOuts

  @moduletag :tmp_dir

  defp repo_root, do: Path.expand("../..", __DIR__)

  defp path(root), do: BoundaryOptOuts.baseline_path(root)

  defp tree(dir, files) do
    File.mkdir_p!(Path.join(dir, "apps/axonn_web"))
    File.write!(Path.join(dir, "apps/axonn_web/mix.exs"), "")
    File.cp!(Path.join(repo_root(), ".gatehouse.exs"), Path.join(dir, ".gatehouse.exs"))

    for {path, text} <- files do
      File.mkdir_p!(Path.dirname(Path.join(dir, path)))
      File.write!(Path.join(dir, path), text)
    end

    dir
  end

  @kept """
  defmodule AxonnWeb.Kept do
    use Boundary, top_level?: true, check: [in: false, out: false]
  end
  """

  @fresh """
  defmodule AxonnWeb.Fresh do
    use Boundary,
      top_level?: true,
      check: [in: false, out: false]
  end
  """

  @tag scenario: "verification/FR-057/S1"
  test "a module gaining an opt-out fails the check, naming it and the row", %{tmp_dir: dir} do
    root =
      tree(dir, %{
        "apps/axonn_web/lib/axonn_web/kept.ex" => @kept,
        "apps/axonn_web/lib/axonn_web/fresh.ex" => @fresh
      })

    opt_outs = BoundaryOptOuts.measure(root)
    previous = BoundaryOptOuts.scan("apps/axonn_web/lib/axonn_web/kept.ex", @kept)
    baseline = BoundaryOptOuts.read("axonn_web\t1\n")
    counts = BoundaryOptOuts.counts(root, opt_outs)

    assert {:error, report} =
             BoundaryOptOuts.verdict(baseline, opt_outs, previous, counts, path(root))

    assert report =~ "ops/baselines/boundary_opt_outs.tsv\taxonn_web\t1"
    assert report =~ "AxonnWeb.Fresh"
    refute report =~ "AxonnWeb.Kept"

    assert {:ok, _report} =
             BoundaryOptOuts.verdict(%{"axonn_web" => 2}, opt_outs, previous, counts, path(root))
  end

  @tag scenario: "verification/FR-057/S2"
  test "writing after an opt-out is removed lowers its row and raises none", %{tmp_dir: dir} do
    root = tree(dir, %{"apps/axonn_web/lib/axonn_web/kept.ex" => @kept})
    counts = BoundaryOptOuts.counts(root, BoundaryOptOuts.measure(root))
    baseline = %{"axonn_web" => 2, "axonn" => 0}

    written =
      baseline
      |> BoundaryOptOuts.lowered(Map.put(counts, "axonn", 3))
      |> BoundaryOptOuts.render()
      |> BoundaryOptOuts.read()

    assert written == %{"axonn_web" => 1, "axonn" => 0}
  end

  @tag scenario: "verification/FR-057/S3"
  test "the shell declares no opt-out" do
    shell =
      repo_root()
      |> BoundaryOptOuts.measure()
      |> Enum.filter(fn {_app, _module, file} ->
        String.starts_with?(file, "packages/lagrange_web_kit/lib/lagrange_web/shell/")
      end)

    assert shell == []
    assert BoundaryOptOuts.scan("packages/lagrange_web_kit/lib/lagrange_web/shell/x.ex", @kept) != []
  end

  @domain_kept """
  defmodule Axonn.Kept do
    use Lagrange.Domain,
      ash: [otp_app: :axonn],
      boundary: [check: [in: false, out: false]]
  end
  """

  @domain_fresh """
  defmodule Axonn.Fresh do
    use Lagrange.Domain,
      ash: [otp_app: :axonn],
      boundary: [check: [in: false, out: false]]
  end
  """

  defp platform(dir, files) do
    File.mkdir_p!(Path.join(dir, "packages/lagrange_platform"))
    File.write!(Path.join(dir, "packages/lagrange_platform/mix.exs"), "")
    tree(dir, files)
  end

  @tag scenario: "verification/FR-087/S1"
  test "an L1 domain gaining an opt-out is reported, naming it and the row", %{tmp_dir: dir} do
    root =
      platform(dir, %{
        "packages/lagrange_platform/lib/lagrange/kept.ex" => @domain_kept,
        "packages/lagrange_platform/lib/lagrange/fresh.ex" => @domain_fresh
      })

    opt_outs = BoundaryOptOuts.measure(root)
    counts = BoundaryOptOuts.counts(root, opt_outs)

    assert {:error, report} =
             BoundaryOptOuts.verdict(
               %{"lagrange_platform" => 1},
               opt_outs,
               [],
               counts,
               path(root)
             )

    assert report =~ "ops/baselines/boundary_opt_outs.tsv\tlagrange_platform\t1"
    assert report =~ "Axonn.Fresh"
  end

  @tag scenario: "verification/FR-087/S2"
  test "an L1 domain dropping its opt-out lowers its row on write", %{tmp_dir: dir} do
    root = platform(dir, %{"packages/lagrange_platform/lib/lagrange/kept.ex" => @domain_kept})
    counts = BoundaryOptOuts.counts(root, BoundaryOptOuts.measure(root))

    written =
      %{"lagrange_platform" => 2}
      |> BoundaryOptOuts.lowered(counts)
      |> BoundaryOptOuts.render()
      |> BoundaryOptOuts.read()

    assert written == %{"lagrange_platform" => 1}
  end

  @tag subject: "Gatehouse.BoundaryOptOuts/committed-baseline-holds-every-app"
  test "the committed baseline holds every app's measured count" do
    root = repo_root()
    counts = BoundaryOptOuts.counts(root, BoundaryOptOuts.measure(root))

    baseline =
      root
      |> Path.join(BoundaryOptOuts.baseline_path(root))
      |> File.read!()
      |> BoundaryOptOuts.read()

    for {app, count} <- counts, do: assert(count <= Map.get(baseline, app, 0), app)
  end
end
