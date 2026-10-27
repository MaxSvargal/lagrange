defmodule Axonn.Platform.PackageTiersTest do
  @moduledoc """
  `platform/FR-060` and `platform/FR-025`: a package module's tier, read from
  its moduledoc, decides whether a product may name it.
  """
  use ExUnit.Case, async: true

  @moduletag slow: "runs the layers task over a tmp tree"

  @declaration %{
    mode: :blocking,
    layers: [
      platform: ["packages/pkg/"],
      product: %{app: ["apps/app/lib/"]}
    ]
  }

  @contexts %{"Billing" => [layer: :l1, exports: [Lagrange.Billing]]}

  defp write!(root, relative, source) do
    path = Path.join(root, relative)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, source)
  end

  defp package!(root) do
    write!(root, "packages/pkg/lib/billing.ex", """
    defmodule Lagrange.Billing do
      @moduledoc "Billing."
      @moduledoc tier: :internal
    end
    """)

    write!(root, "packages/pkg/lib/public.ex", """
    defmodule Axonn.Pkg.Public do
      @moduledoc "A promise."
    end
    """)

    write!(root, "packages/pkg/lib/behaviour.ex", """
    defmodule Axonn.Pkg.Behaviour do
      @moduledoc \"\"\"
      What a product implements.
      \"\"\"
      @moduledoc tier: :extension
      @callback run() :: :ok
    end
    """)

    write!(root, "packages/pkg/lib/helper.ex", """
    defmodule Axonn.Pkg.Helper do
      @moduledoc "Changes at will."
      @moduledoc tier: :internal, facade: Axonn.Pkg.Public
    end
    """)

    write!(root, "packages/pkg/lib/hidden.ex", """
    defmodule Axonn.Pkg.Hidden do
      @moduledoc false
    end
    """)

    write!(root, "apps/app/lib/own.ex", "defmodule Axonn.App.Own do\n  @moduledoc false\nend\n")
  end

  defp layers(root) do
    write!(root, "ops/layers.exs", inspect(@declaration, limit: :infinity))
    write!(root, "ops/contexts.exs", inspect(@contexts, limit: :infinity))

    {status, output} =
      ExUnit.CaptureIO.with_io(fn -> Mix.Tasks.Ops.Layers.main(["check", "--root", root]) end)

    {output, status}
  end

  @tag :tmp_dir
  @tag scenario: "platform/FR-060/S1"
  test "only the internal module named across packages is a violation", %{tmp_dir: root} do
    package!(root)

    write!(root, "apps/app/lib/page.ex", """
    defmodule Axonn.App.Page do
      @moduledoc "A product page."
      alias Axonn.Pkg.Behaviour
      @behaviour Behaviour
      def run, do: Axonn.Pkg.Public
      def help, do: Axonn.Pkg.Helper
    end
    """)

    assert Ops.Layers.violations(root, @declaration, @contexts) == [
             {:private, "apps/app/lib/page.ex", Axonn.Pkg.Helper}
           ]

    {output, 1} = layers(root)
    assert output =~ "private apps/app/lib/page.ex Axonn.Pkg.Helper: use Axonn.Pkg.Public"
  end

  @tag :tmp_dir
  @tag subject: "platform/FR-025/S1/internal-by-tier"
  test "a product naming an exported, an internal and its own module flags the internal one",
       %{tmp_dir: root} do
    package!(root)

    write!(root, "apps/app/lib/checkout.ex", """
    defmodule Axonn.App.Checkout do
      @moduledoc "Checkout."
      def ok, do: Lagrange.Billing
      def bad, do: Axonn.Pkg.Hidden
      def own, do: Axonn.App.Own
    end
    """)

    assert Ops.Layers.violations(root, @declaration, @contexts) == [
             {:private, "apps/app/lib/checkout.ex", Axonn.Pkg.Hidden}
           ]
  end

  @tag :tmp_dir
  @tag scenario: "platform/FR-060/S2"
  test "a package module with no moduledoc fails the check, saying how to place it", %{
    tmp_dir: root
  } do
    package!(root)
    assert {_, 0} = layers(root)

    write!(root, "packages/pkg/lib/bare.ex", """
    defmodule Axonn.Pkg.Bare do
      def run, do: :ok
    end
    """)

    {output, 1} = layers(root)

    assert output =~
             "undocumented packages/pkg/lib/bare.ex Axonn.Pkg.Bare: write a @moduledoc, with tier: :extension or tier: :internal where it is not public"

    assert output =~ "layer violations: 1"
  end
end
