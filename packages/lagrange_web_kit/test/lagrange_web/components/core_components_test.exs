defmodule LagrangeWeb.CoreComponentsTest do
  @moduledoc """
  Every form field is the UI kit's: `Input.input/1`, `Textarea.textarea/1`
  and `Checkbox.checkbox/1` render the kit's field classes and drawn box,
  and a kit module's `<.icon>` is `CoreComponents.icon/1`.
  """
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias LagrangeWeb.Shell.UI.Checkbox
  alias LagrangeWeb.Shell.UI.Helpers
  alias LagrangeWeb.Shell.UI.Input
  alias LagrangeWeb.Shell.UI.Textarea

  defp class_of(html, tag) do
    [_, class] = Regex.run(~r/<#{tag}[^>]*class="([^"]*)"/, html)
    class
  end

  @tag subject: "LagrangeWeb.Shell.CoreComponents/text-field-wears-kit-inputs"
  test "a text field wears the kit input's classes (studio/FR-039/S1)" do
    html = render_component(&Input.input/1, %{name: "n", value: ""})

    assert class_of(html, "input") == Helpers.input_class()
  end

  @tag subject: "LagrangeWeb.Shell.CoreComponents/textarea-wears-kit-textareas-classes"
  test "a textarea wears the kit textarea's classes (studio/FR-039/S1)" do
    html = render_component(&Textarea.textarea/1, %{name: "n", value: ""})

    assert class_of(html, "textarea") == Helpers.textarea_class()
  end

  @tag subject: "LagrangeWeb.Shell.CoreComponents/checkbox-kits-drawn-box-still"
  test "a checkbox is the kit's drawn box, still one submitted checkbox (studio/FR-039/S1)" do
    html = render_component(&Checkbox.checkbox/1, %{id: "c", name: "c", value: true})

    assert html =~ ~s(data-part="check")
    assert [_] = Regex.scan(~r/type="checkbox"/, html)
    assert [_] = Regex.scan(~r/type="hidden"/, html)
    # The attribute, not the `checked:` variants in the class list.
    assert html =~ ~r/\schecked[\s\/>]/
  end

  # A kit module's `<.icon>` is
  # `CoreComponents.icon/1`, and it passes a decorative mark through.
  defmodule KitIconCaller do
    use LagrangeWeb.Shell.UI, :component

    def decorative(assigns) do
      ~H"""
      <.icon name="lucide-x" />
      """
    end
  end

  @tag subject: "LagrangeWeb.Shell.CoreComponents/icon-rendered-kit-module-keeps"
  test "an icon rendered from a kit module keeps aria-hidden on its span (studio/FR-039/S1)" do
    html = render_component(&KitIconCaller.decorative/1, %{})

    assert html =~ ~r/<span[^>]*class="lucide-x\s*"[^>]*aria-hidden="true"/
    assert [_] = Regex.scan(~r/aria-hidden/, html)
  end

  @tag subject: "LagrangeWeb.Shell.CoreComponents/name-outside-pinned-lucide-set"
  test "a name outside the pinned Lucide set is refused, not drawn empty (studio/FR-264/S1)" do
    assert_raise ArgumentError, fn ->
      render_component(&LagrangeWeb.Shell.CoreComponents.icon/1, %{name: "lucide-not-a-glyph"})
    end

    assert_raise ArgumentError, fn ->
      render_component(&LagrangeWeb.Shell.CoreComponents.icon/1, %{name: "hero-x-mark"})
    end

    assert render_component(&LagrangeWeb.Shell.CoreComponents.icon/1, %{name: "lucide-x"}) =~
             "lucide-x"
  end
end
