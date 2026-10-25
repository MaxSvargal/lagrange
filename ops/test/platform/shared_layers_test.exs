defmodule Axonn.Platform.SharedLayersTest do
  @moduledoc """
  `platform/FR-044`, `platform/FR-045` and `platform/FR-046`: product layers, the capability
  layer and the violation ceiling.
  """
  use ExUnit.Case, async: true

  @moduletag slow: "runs the layers task over a tmp tree"

  defp declaration(extra) do
    Map.merge(
      %{
        mode: :report,
        layers: [
          capability: ["apps/shared/lib/"],
          product: %{a: ["apps/a/lib/"], b: ["apps/b/lib/"]}
        ]
      },
      Map.new(extra)
    )
  end

  defp write!(root, relative, source) do
    path = Path.join(root, relative)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, source)
  end

  defp tree!(root) do
    write!(root, "apps/a/lib/a.ex", "defmodule Axonn.A.Thing, do: nil\n")
    write!(root, "apps/b/lib/b.ex", "defmodule Axonn.B.Thing, do: nil\n")

    write!(root, "apps/shared/lib/api.ex", """
    defmodule Axonn.Shared.Api do
      @moduledoc "The shared API."
    end
    """)

    write!(root, "apps/shared/lib/inner.ex", """
    defmodule Axonn.Shared.Inner do
      @moduledoc "Changes at will."
      @moduledoc tier: :internal
    end
    """)
  end

  defp violations(root, extra \\ []), do: Ops.Layers.violations(root, declaration(extra), %{})

  @tag :tmp_dir
  @tag scenario: "platform/FR-044/S1"
  test "a file of one product naming a module of another is sideways", %{tmp_dir: root} do
    tree!(root)

    write!(
      root,
      "apps/a/lib/uses_b.ex",
      "defmodule Axonn.A.UsesB do\n  def b, do: Axonn.B.Thing\nend\n"
    )

    assert violations(root) == [{:sideways, "apps/a/lib/uses_b.ex", Axonn.B.Thing}]
  end

  @tag :tmp_dir
  @tag scenario: "platform/FR-044/S1"
  @tag subject: "platform/FR-044/S1/product-naming-own-module-or-unkeyed"
  test "a product naming its own module, or an unkeyed product list, is no violation", %{
    tmp_dir: root
  } do
    tree!(root)

    write!(
      root,
      "apps/a/lib/own.ex",
      "defmodule Axonn.A.Own do\n  def a, do: Axonn.A.Thing\nend\n"
    )

    assert violations(root) == []

    flat = declaration(layers: [product: ["apps/a/lib/", "apps/b/lib/"]])

    write!(
      root,
      "apps/a/lib/uses_b.ex",
      "defmodule Axonn.A.UsesB do\n  def b, do: Axonn.B.Thing\nend\n"
    )

    assert Ops.Layers.violations(root, flat, %{}) == []
  end

  @tag :tmp_dir
  @tag scenario: "platform/FR-045/S1"
  test "a capability file naming a product module is upward", %{tmp_dir: root} do
    tree!(root)

    write!(
      root,
      "apps/shared/lib/leak.ex",
      "defmodule Axonn.Shared.Leak do\n  def a, do: Axonn.A.Thing\nend\n"
    )

    assert violations(root) == [{:upward, "apps/shared/lib/leak.ex", Axonn.A.Thing}]
  end

  @tag :tmp_dir
  @tag scenario: "platform/FR-045/S2"
  test "a product naming a public capability module passes; a private one is flagged", %{
    tmp_dir: root
  } do
    tree!(root)

    write!(
      root,
      "apps/a/lib/uses.ex",
      "defmodule Axonn.A.Uses do\n  def ok, do: Axonn.Shared.Api\n  def bad, do: Axonn.Shared.Inner\nend\n"
    )

    assert violations(root) == [{:private, "apps/a/lib/uses.ex", Axonn.Shared.Inner}]
  end

  defp layers(argv) do
    {status, output} = ExUnit.CaptureIO.with_io(fn -> Mix.Tasks.Ops.Layers.main(argv) end)
    {output, status}
  end

  defp check(root, declaration) do
    write!(root, "ops/layers.exs", inspect(declaration, limit: :infinity))
    write!(root, "ops/contexts.exs", "%{}\n")
    layers(["check", "--root", root])
  end

  @tag :tmp_dir
  @tag scenario: "platform/FR-046/S1"
  test "the check passes at the ceiling and fails one above it", %{tmp_dir: root} do
    tree!(root)

    write!(
      root,
      "apps/a/lib/uses_b.ex",
      "defmodule Axonn.A.UsesB do\n  def b, do: Axonn.B.Thing\nend\n"
    )

    assert {_, 0} = check(root, declaration(ceiling: 1))

    write!(
      root,
      "apps/a/lib/more.ex",
      "defmodule Axonn.A.More do\n  def b, do: Axonn.B.Thing\nend\n"
    )

    assert {out, 1} = check(root, declaration(ceiling: 1))
    assert out =~ "sideways apps/a/lib/more.ex Axonn.B.Thing"
    assert out =~ "exceed the ceiling of 1"
  end

  @tag :tmp_dir
  @tag scenario: "platform/FR-046/S1"
  @tag subject: "platform/FR-046/S1/ceiling-zero-blocks-repository-at-ceiling"
  test "a ceiling of zero blocks, and the repository is at its ceiling" do
    root = Path.expand("../../..", __DIR__)
    declaration = Ops.Layers.declaration(root)

    assert declaration[:ceiling] == 0
    assert declaration[:mode] == :blocking
    assert Ops.Layers.violations(root, declaration, Ops.ContextExports.contexts(root)) == []
  end
end
