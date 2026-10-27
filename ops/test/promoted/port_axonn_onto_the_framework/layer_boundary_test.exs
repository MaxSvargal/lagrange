defmodule Axonn.Promoted.PortAxonnOntoTheFramework.LayerBoundaryTest do
  @moduledoc """
  Promoted out of the archived change port-axonn-onto-the-framework.

  `platform/FR-025/S1` -- a product file naming a private platform module is flagged; a public one passes.
  `platform/FR-025/S2` -- a framework file naming a product module is flagged.
  `platform/FR-025/S3` -- report mode prints the count and exits 0.
  `platform/FR-025/S4` -- blocking mode exits non-zero on a violation and 0 on none.
  `platform/FR-025/S5` -- the umbrella is blocking and has no violation.
  """
  use ExUnit.Case, async: true

  @moduletag slow: "runs the layers task and walks the umbrella"

  @layers Ops.Layers

  defp repo_root, do: Path.expand("../../../..", __DIR__)

  defp layers(argv) do
    {status, output} = ExUnit.CaptureIO.with_io(fn -> Mix.Tasks.Ops.Layers.main(argv) end)
    {output, status}
  end

  defp declaration(mode) do
    %{
      mode: mode,
      layers: [
        platform: ["apps/axonn/lib/axonn/billing/"],
        framework: ["apps/axonn/lib/axonn/engine/", "apps/axonn_web/lib/axonn_web/components/ui/"],
        product: ["apps/axonn/lib/axonn/design/", "apps/axonn_web/lib/"]
      ]
    }
  end

  @contexts %{
    "Billing" => [layer: :l1, exports: [Lagrange.Billing]],
    "Engine" => [layer: :l2, exports: [Lagrange.Engine]],
    "Design" => [layer: :l3, exports: [Axonn.Design.Page]]
  }

  defp write!(root, relative, source) do
    path = Path.join(root, relative)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, source)
  end

  defp platform!(root) do
    write!(
      root,
      "apps/axonn/lib/axonn/billing.ex",
      "defmodule Lagrange.Billing do\n  def charge, do: :ok\nend\n"
    )

    write!(root, "apps/axonn/lib/axonn/billing/ledger.ex", """
    defmodule Lagrange.Billing.Ledger do
      def write, do: Lagrange.Billing.charge()
    end
    """)

    write!(root, "apps/axonn/lib/axonn/design/page.ex", "defmodule Axonn.Design.Page, do: nil\n")
  end

  defp violating!(root) do
    platform!(root)

    write!(root, "apps/axonn/lib/axonn/design/checkout.ex", """
    defmodule Axonn.Design.Checkout do
      def ok, do: Lagrange.Billing.charge()
      def bad, do: Lagrange.Billing.Ledger.write()
      def own, do: Axonn.Design.Page
    end
    """)
  end

  defp clean!(root) do
    platform!(root)

    write!(root, "apps/axonn/lib/axonn/design/checkout.ex", """
    defmodule Axonn.Design.Checkout do
      def ok, do: Lagrange.Billing.charge()
    end
    """)
  end

  defp run_check(root, mode) do
    write!(root, "ops/layers.exs", inspect(declaration(mode), limit: :infinity))
    write!(root, "ops/contexts.exs", inspect(@contexts, limit: :infinity))

    layers(["check", "--root", root])
  end

  @tag :tmp_dir
  @tag scenario: "platform/FR-025/S1"
  test "a product file naming an unexported platform module is the one violation", %{
    tmp_dir: root
  } do
    violating!(root)

    assert @layers.violations(root, declaration(:report), @contexts) == [
             {:private, "apps/axonn/lib/axonn/design/checkout.ex", Lagrange.Billing.Ledger}
           ]
  end

  @tag :tmp_dir
  @tag scenario: "platform/FR-025/S2"
  test "a framework file naming a product module is flagged, by alias and in the web shell",
       %{tmp_dir: root} do
    platform!(root)

    write!(root, "apps/axonn/lib/axonn/engine/runner.ex", """
    defmodule Lagrange.Engine.Runner do
      alias Axonn.Design.Page
      def page, do: Page
      def ledger, do: Lagrange.Billing.Ledger.write()
    end
    """)

    write!(
      root,
      "apps/axonn_web/lib/axonn_web/studio/canvas.ex",
      "defmodule AxonnWeb.Studio.Canvas, do: nil\n"
    )

    write!(root, "apps/axonn_web/lib/axonn_web/components/ui/nav.ex", """
    defmodule AxonnWeb.Components.UI.Nav do
      def canvas, do: AxonnWeb.Studio.Canvas
    end
    """)

    assert @layers.violations(root, declaration(:report), @contexts) == [
             {:upward, "apps/axonn/lib/axonn/engine/runner.ex", Axonn.Design.Page},
             {:upward, "apps/axonn_web/lib/axonn_web/components/ui/nav.ex",
              AxonnWeb.Studio.Canvas}
           ]
  end

  @tag :tmp_dir
  @tag scenario: "platform/FR-025/S3"
  test "report mode prints each violation and the count, and exits 0", %{tmp_dir: root} do
    violating!(root)

    {output, status} = run_check(root, :report)

    assert status == 0, output
    assert output =~ "Lagrange.Billing.Ledger"
    assert output =~ ~r/^layer violations: 1$/m, output
  end

  @tag :tmp_dir
  @tag scenario: "platform/FR-025/S4"
  test "blocking mode exits non-zero on a violation and 0 on a clean tree", %{tmp_dir: root} do
    violating!(Path.join(root, "violating"))
    clean!(Path.join(root, "clean"))

    {output, status} = run_check(Path.join(root, "violating"), :blocking)
    assert status != 0, output
    assert output =~ ~r/^layer violations: 1$/m, output

    {output, status} = run_check(Path.join(root, "clean"), :blocking)
    assert status == 0, output
    assert output =~ ~r/^layer violations: 0$/m, output
  end

  @tag scenario: "platform/FR-025/S5"
  test "the umbrella's declaration is blocking and the tree has no layer violation" do
    declaration = @layers.declaration(repo_root())
    contexts = Ops.ContextExports.contexts(repo_root())

    assert declaration[:mode] == :blocking
    assert @layers.violations(repo_root(), declaration, contexts) == []
  end
end
