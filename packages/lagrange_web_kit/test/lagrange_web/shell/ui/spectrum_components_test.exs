defmodule LagrangeWeb.Shell.UI.SpectrumComponentsTest do
  @moduledoc """
  The Spectrum UI kit's components, rendered.

  ## What these assert, and what they deliberately do not

  Each of these components exists because the surface was *improvising* it
  (finding **L**): an ActionGroup was a hand-rolled `<div>` of buttons three
  times over, a SegmentedControl was five outline pills, a NumberField was a
  bare `<input type=number>`. What makes the improvisation a defect is not the
  markup — it is that the improvised version was missing something a person
  needs, and it was missing something different each time.

  So these tests assert **the thing the improvisation left out**: the toolbar
  role, the checked state, the clamped bound, the required heading. They do not
  assert class strings. A class assertion would pass against a component that
  looks right and announces as nothing, and would fail the first time a
  Tailwind utility is reordered — wrong on both sides.
  """
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias LagrangeWeb.Shell.UI.ActionButton
  alias LagrangeWeb.Shell.UI.ActionGroup
  alias LagrangeWeb.Shell.UI.IllustratedMessage
  alias LagrangeWeb.Shell.UI.InlineAlert
  alias LagrangeWeb.Shell.UI.ProgressCircle
  alias LagrangeWeb.Shell.UI.SegmentedControl

  describe "ActionButton" do
    @tag subject: "LagrangeWeb.Shell.UI.ActionButton/quiet-pressable-unselected-default"
    test "is quiet, pressable and unselected by default" do
      html = render_component(&ActionButton.action_button/1, %{inner_block: slot("Zoom in")})

      assert html =~ ~s(data-press)

      refute html =~ ~s(aria-pressed),
             """
             An ActionButton that is not part of a toggle set announced a
             pressed state.

             `aria-pressed="false"` on a plain action tells a screen reader
             the control is a toggle that happens to be off, which is a
             different control from the one that is there.
             """

      # ⚠️ `border-input`, not `border`. `border-transparent` and
      # `border-border` appear in other class strings, and a bare substring
      # match on "border" reports a resting border on a button that has none.
      refute html =~ "border-input",
             "quiet is the default: an ActionButton in a toolbar carries no resting border"
    end

    @tag subject: "LagrangeWeb.Shell.UI.ActionButton/selected-action-says-accessibility-tree"
    test "a selected action says so in the accessibility tree, not only in colour" do
      html =
        render_component(&ActionButton.action_button/1, %{
          selected: true,
          inner_block: slot("Grid")
        })

      assert html =~ ~s(aria-pressed="true")

      assert html =~ ~s(data-selected="true"),
             "the browser suite locates selection by attribute, not by class"
    end

    @tag subject: "LagrangeWeb.Shell.UI.ActionButton/unselected-toggle-says-aria-pressed"
    test "an unselected toggle says aria-pressed=false; a plain action says nothing" do
      toggle =
        render_component(&ActionButton.action_button/1, %{
          selected: false,
          inner_block: slot("Grid")
        })

      plain = render_component(&ActionButton.action_button/1, %{inner_block: slot("Grid")})

      assert toggle =~ ~s(aria-pressed="false")
      refute plain =~ "aria-pressed"
    end

    @tag subject: "LagrangeWeb.Shell.UI.ActionButton/outlined-adds-border-quiet-button"
    test "outlined adds the border a quiet button omits" do
      html =
        render_component(&ActionButton.action_button/1, %{
          emphasis: "outlined",
          inner_block: slot("Fit")
        })

      assert html =~ "border-input"
    end
  end

  describe "ActionGroup" do
    @tag subject: "LagrangeWeb.Shell.UI.ActionButton/announces-toolbar-orientation-name"
    test "announces as a toolbar with an orientation and a name" do
      html =
        render_component(&ActionGroup.action_group/1, %{
          label: "Canvas zoom",
          inner_block: slot("...")
        })

      assert html =~ ~s(role="toolbar")
      assert html =~ ~s(aria-orientation="horizontal")

      assert html =~ ~s(aria-label="Canvas zoom"),
             """
             A toolbar of icon-only actions with no accessible name announces
             as an unnamed group of unnamed buttons. This is the whole reason
             the group is a component rather than a `<div class="flex">`.
             """
    end

    @tag subject: "LagrangeWeb.Shell.UI.ActionButton/vertical-group-says-vertical"
    test "a vertical group says vertical" do
      html =
        render_component(&ActionGroup.action_group/1, %{
          orientation: "vertical",
          inner_block: slot("...")
        })

      assert html =~ ~s(aria-orientation="vertical")
    end
  end

  describe "SegmentedControl" do
    defp control(value) do
      render_component(&SegmentedControl.segmented_control/1, %{
        value: value,
        label: "Density",
        segment: [
          %{__slot__: :segment, value: "fit", inner_block: fn _, _ -> "Fit" end},
          %{__slot__: :segment, value: "full", inner_block: fn _, _ -> "100%" end}
        ]
      })
    end

    @tag subject: "LagrangeWeb.Shell.UI.ActionButton/exactly-segment-checked-holding-value"
    test "exactly one segment is checked, and it is the one holding the value" do
      html = control("full")

      assert html =~ ~s(role="radiogroup")

      checked = Regex.scan(~r/aria-checked="true"/, html)

      assert length(checked) == 1,
             """
             #{length(checked)} segments announced themselves as checked.

             A radiogroup with two checked members is not a choice, and a
             radiogroup with none is a control a screen reader reports as
             having no current value.
             """

      assert html =~ ~s(phx-value-segment="full")
    end

    @tag subject: "LagrangeWeb.Shell.UI.ActionButton/value-matching-no-segment-leaves"
    test "a value matching no segment leaves none checked rather than guessing" do
      refute control("nonsense") =~ ~s(aria-checked="true")
    end

    @tag subject: "LagrangeWeb.Shell.UI.ActionButton/track-keeps-4px-corner-generic"
    test "the track keeps its 4px corner and the generic segment part" do
      html = control("fit")
      refute html =~ "rounded-full"
      assert html =~ ~s(data-part="segment")
    end
  end

  describe "InlineAlert" do
    @tag subject: "LagrangeWeb.Shell.UI.ActionButton/severity-reaches-reader-words-not"
    test "the severity reaches a reader as words, not only as a border colour" do
      html =
        render_component(&InlineAlert.inline_alert/1, %{
          role_name: "negative",
          heading: "The design stopped before finishing",
          inner_block: slot("The producer closed the stream.")
        })

      assert html =~ ~s(role="alert")
      assert html =~ ~s(data-alert-role="negative")

      assert html =~ "The design stopped before finishing",
             """
             `studio/FR-162`: a distinction carried only by colour is a
             distinction about one man in twelve cannot make, and one nobody
             can make in a screen reader. The heading is required for that
             reason and this asserts it is rendered.
             """

      assert html =~ ~s(aria-hidden="true"), "the glyph is a second channel, never the only one"
    end

    @tag subject: "LagrangeWeb.Shell.UI.ActionButton/role-visually-distinct-others"
    test "each role is visually distinct from the others" do
      borders =
        for role <- ~w(neutral informative positive notice negative) do
          html =
            render_component(&InlineAlert.inline_alert/1, %{
              role_name: role,
              heading: "h",
              inner_block: slot("b")
            })

          [_, border] = Regex.run(~r/(border-[a-z-]+)"/, html)
          border
        end

      assert length(Enum.uniq(borders)) == length(borders),
             "two roles rendered the same tone: #{inspect(borders)}"
    end
  end

  describe "IllustratedMessage" do
    @tag subject: "LagrangeWeb.Shell.UI.ActionButton/says-what-absent-illustration-says"
    test "says what is absent, and the illustration says nothing" do
      html =
        render_component(&IllustratedMessage.illustrated_message/1, %{
          heading: "No designs yet",
          inner_block: slot("Describe what you want.")
        })

      assert html =~ "No designs yet"
      assert html =~ "Describe what you want."
      assert html =~ ~s(aria-hidden="true")
    end

    @tag subject: "LagrangeWeb.Shell.UI.ActionButton/action-slot-optional-absent-unused"
    test "the action slot is optional and absent when unused" do
      html =
        render_component(&IllustratedMessage.illustrated_message/1, %{heading: "Nothing here"})

      refute html =~ ~s(data-part="illustrated-action")
    end
  end

  describe "ProgressCircle" do
    @tag subject: "LagrangeWeb.Shell.UI.ActionButton/determinate-circle-reports-value-assistive"
    test "a determinate circle reports its value to assistive technology" do
      html = render_component(&ProgressCircle.progress_circle/1, %{value: 62, label: "Design"})

      assert html =~ ~s(role="progressbar")
      assert html =~ ~s(aria-valuenow="62")
      assert html =~ ~s(data-indeterminate="false")
      refute html =~ "ax-spin", "a determinate circle fills; it does not spin"
    end

    @tag subject: "LagrangeWeb.Shell.UI.ActionButton/indeterminate-circle-spins-reports-no"
    test "an indeterminate circle spins and reports no value" do
      html =
        render_component(&ProgressCircle.progress_circle/1, %{
          indeterminate: true,
          label: "Starting"
        })

      assert html =~ "ax-spin"
      assert html =~ ~s(data-indeterminate="true")

      refute html =~ "aria-valuenow",
             """
             An indeterminate progress indicator that reports a value reports a
             false one. `aria-valuenow` being absent is what tells assistive
             technology the progress is unknown rather than zero.
             """
    end

    @tag subject: "LagrangeWeb.Shell.UI.ActionButton/value-outside-range-clamped-rather"
    test "a value outside the range is clamped rather than drawn off the ring" do
      assert render_component(&ProgressCircle.progress_circle/1, %{value: 140}) =~
               ~s(aria-valuenow="100")

      assert render_component(&ProgressCircle.progress_circle/1, %{value: -20}) =~
               ~s(aria-valuenow="0")
    end
  end

  defp slot(text), do: [%{__slot__: :inner_block, inner_block: fn _, _ -> text end}]
end
