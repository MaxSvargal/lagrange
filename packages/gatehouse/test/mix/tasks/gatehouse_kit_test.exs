defmodule Mix.Tasks.Gatehouse.KitTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp project(root, files) do
    File.write!(Path.join(root, ".gatehouse.exs"), ~s([kit: [paths: ["lib/shop_web/ui/*.ex"]]]))

    for {rel, body} <- files do
      path = Path.join([root, "lib/shop_web/ui", rel])
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, body)
    end

    root
  end

  defp kit(root) do
    Mix.shell(Mix.Shell.IO)

    try do
      capture_io(fn ->
        Gatehouse.Config.with_override(:root, root, fn -> Mix.Tasks.Gatehouse.Kit.run([]) end)
      end)
    after
      Mix.shell(Mix.Shell.Process)
    end
  end

  @button """
  defmodule ShopWeb.UI.Button do
    @moduledoc \"\"\"
    A button: the one way a person
    acts on a page.

    ## Variants

    Many.
    \"\"\"
    use Phoenix.Component

    def button(assigns), do: ~H""
    def icon_button(assigns), do: ~H""
    defp classes(assigns), do: assigns
    def variant(name), do: name
  end
  """

  @tag scenario: "verification/FR-1340/S1"
  test "the catalogue names each kit module, its components and its first paragraph",
       %{tmp_dir: root} do
    project(root, %{
      "button.ex" => @button,
      "classes.ex" =>
        "defmodule ShopWeb.UI.Classes do\n  @moduledoc \"Helpers.\"\n  def merge(a, b), do: a <> b\nend\n"
    })

    assert kit(root) ==
             "ShopWeb.UI.Button\n  <.button> <.icon_button>\n  A button: the one way a person acts on a page.\n"
  end

  @tag scenario: "verification/FR-1341/S1"
  test "a kit module with components and no purpose is a finding; a helper or hidden module is not",
       %{tmp_dir: root} do
    project(root, %{
      "button.ex" => @button,
      "badge.ex" =>
        "defmodule ShopWeb.UI.Badge do\n  @moduledoc tier: :public\n  @moduledoc \"\"\n  def badge(assigns), do: assigns\nend\n",
      "helpers.ex" =>
        "defmodule ShopWeb.UI.Helpers do\n  @moduledoc false\n  def field(assigns), do: assigns\nend\n",
      "tag.ex" => "defmodule ShopWeb.UI.Tag do\n  def tag(assigns), do: assigns\nend\n",
      "classes.ex" => "defmodule ShopWeb.UI.Classes do\n  def merge(a, b), do: a <> b\nend\n"
    })

    assert [badge, tag] = Enum.sort_by(Gatehouse.Kit.findings(root), & &1.file)
    assert %{file: "lib/shop_web/ui/badge.ex", line: 1, rule: "kit"} = badge
    assert badge.message =~ "ShopWeb.UI.Badge draws 1 components and states no purpose"
    assert %{file: "lib/shop_web/ui/tag.ex"} = tag
  end
end
