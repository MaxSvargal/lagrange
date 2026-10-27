defmodule Axonn.Promoted.PortAxonnOntoTheFramework.LayerMeasureTest do
  @moduledoc """
  Promoted out of the archived change port-axonn-onto-the-framework.

  `platform/FR-024/S1` -- lines per layer for a fixture tree, longest path deciding.
  `platform/FR-024/S2` -- the task prints the same lines per layer.
  `platform/FR-024/S3` -- the umbrella's declaration covers every lib file.
  """
  use ExUnit.Case, async: true

  @layers Ops.Layers

  defp repo_root, do: Path.expand("../../../..", __DIR__)

  defp layers(argv) do
    {status, output} = ExUnit.CaptureIO.with_io(fn -> Mix.Tasks.Ops.Layers.main(argv) end)
    {output, status}
  end

  @declaration %{
    mode: :report,
    layers: [
      library: ["packages/left_pad/"],
      platform: ["apps/axonn/lib/axonn/billing/"],
      framework: ["apps/axonn/lib/axonn/engine/", "apps/axonn_web/lib/axonn_web/components/ui/"],
      product: ["apps/axonn/lib/axonn/design/", "apps/axonn_web/lib/"]
    ]
  }

  defp write!(root, relative, source) do
    path = Path.join(root, relative)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, source)
  end

  defp fixture!(root) do
    write!(
      root,
      "apps/axonn/lib/axonn/engine/run.ex",
      "defmodule Lagrange.Engine.Run do\n  def id, do: 1\nend\n"
    )

    write!(root, "apps/axonn/lib/axonn/billing/plan.ex", "defmodule Lagrange.Billing.Plan do\nend\n")

    write!(
      root,
      "apps/axonn/lib/axonn/design/page.ex",
      "defmodule Axonn.Design.Page do\n  def a, do: 1\n  def b, do: 2\nend\n"
    )

    write!(
      root,
      "apps/axonn_web/lib/axonn_web/live/page_live.ex",
      "defmodule AxonnWeb.PageLive, do: nil\n"
    )

    write!(root, "apps/axonn_web/lib/axonn_web/live/page_live.html.heex", "<div>\n</div>\n")

    write!(
      root,
      "apps/axonn_web/lib/axonn_web/components/ui/button.ex",
      "defmodule AxonnWeb.Components.UI.Button do\nend\n"
    )

    write!(root, "packages/left_pad/lib/left_pad.ex", "defmodule LeftPad, do: nil\n")
    write!(root, "apps/axonn/lib/axonn/stray.ex", "defmodule Axonn.Stray, do: nil\n")
    write!(root, "apps/axonn/test/axonn/engine/run_test.exs", String.duplicate("# x\n", 10))
    write!(root, "packages/left_pad/test/left_pad_test.exs", String.duplicate("# x\n", 10))
  end

  @tag :tmp_dir
  @tag scenario: "platform/FR-024/S1"
  test "lines per layer over lib files, the longest declared path deciding", %{tmp_dir: root} do
    fixture!(root)

    assert @layers.measure(root, @declaration) == %{
             framework: 5,
             platform: 2,
             product: 7,
             library: 1,
             unassigned: 1
           }
  end

  @tag :tmp_dir
  @tag scenario: "platform/FR-024/S2"
  test "the task prints lines per layer for the tree under --root", %{tmp_dir: root} do
    fixture!(root)
    write!(root, "ops/layers.exs", inspect(@declaration, limit: :infinity))
    write!(root, "ops/contexts.exs", "%{}")

    {output, status} =
      layers(["measure", "--root", root])

    assert status == 0, output

    for {layer, lines} <- [framework: 5, platform: 2, product: 7, library: 1, unassigned: 1] do
      assert output =~ ~r/^#{layer}\s+#{lines}$/m, "no `#{layer} #{lines}` line in:\n#{output}"
    end
  end

  @tag scenario: "platform/FR-024/S3"
  test "the umbrella's declaration covers every lib file and names only paths that exist" do
    declaration = @layers.declaration(repo_root())

    assert @layers.measure(repo_root(), declaration)[:unassigned] == 0

    for {_layer, paths} <- declaration[:layers],
        path <- if(is_map(paths), do: paths |> Map.values() |> List.flatten(), else: paths) do
      assert File.exists?(Path.join(repo_root(), path)), "#{path} is declared but does not exist"
    end
  end
end
