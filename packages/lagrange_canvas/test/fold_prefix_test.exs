defmodule LagrangeCanvas.FoldPrefixTest do
  @moduledoc """
  The fold's marks take the product's prefix, `data-lagrange` when none is
  configured (`platform/FR-274/S3`). The configured case runs in a child VM
  started with the prefix, so this suite sets no application environment.
  """
  use ExUnit.Case, async: true

  alias LagrangeCanvas.Fold

  @v "variant-1"

  defp doc(body), do: "<!doctype html><html><head></head><body>" <> body <> "</body></html>"

  defp source(prefix), do: doc(~s(<p #{prefix}-element="keep">a</p><p>b</p>))

  defp edits,
    do: [
      %{seq: 1, identity: "#{@v}:0", property: "text", value: "B"},
      %{seq: 2, identity: "keep", property: "text", value: "A"},
      %{seq: 3, identity: "#{@v}:0", property: "token", value: "--accent: #ff0000"}
    ]

  defp fold(prefix), do: Fold.fold(source(prefix), edits(), @v)

  defp configured(prefix) do
    paths = Enum.flat_map(:code.get_path(), &["-pa", List.to_string(&1)])

    code = """
    :ok = Application.load(:lagrange_canvas)
    IO.write(LagrangeCanvas.Fold.fold(#{inspect(source(prefix))}, #{inspect(edits())}, #{inspect(@v)}))
    """

    {out, 0} =
      System.cmd(
        System.find_executable("elixir"),
        paths ++ ["--erl", "-lagrange_canvas attribute_prefix <<\"#{prefix}\">>", "-e", code]
      )

    out
  end

  @tag subject: "platform/FR-274/S3"
  test "the marks take data-lagrange unset and the configured prefix when set" do
    folded = fold("data-lagrange")
    assert folded =~ ~s(<p data-lagrange-element="keep">A</p><p>B</p>)
    assert folded =~ "<style data-lagrange-theme"
    refute folded =~ "data-lagrange-fold"

    folded = configured("data-acme")
    assert folded =~ ~s(<p data-acme-element="keep">A</p><p>B</p>)
    assert folded =~ "<style data-acme-theme"
    refute folded =~ "data-lagrange"
  end
end
