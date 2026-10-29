defmodule LagrangeWeb.Components.Studio.StateTest do
  @moduledoc """
  The state vocabulary carries its distinction in words and in `data-state`,
  and refuses to render an unavailability with no stated reason.

  ## What each half of the rule needs from a test, and why one is not enough

  The requirement is that a state distinction is carried as TEXT **and** as a
  `data-*` attribute, never by colour alone. Those are two failures with two
  shapes:

    * A component that renders five distinct `data-state` values and the same
      four words for two of them passes every attribute assertion and tells a
      reader nothing. The text assertions below are pairwise on the words.
    * A component that renders five distinct sentences and no attribute is
      legible and unassertable -- every browser check that wanted to locate a
      state would have to anchor on a class, which
      `AxonnWeb.Browser.SelectorDisciplineTest` forbids and states why.

  So both are asserted, per state and per surface value, and neither is
  inferred from the other.

  ## The unavailable case is asserted as an error, not as an absence

  `:unavailable`'s whole content is the reason. A component that rendered it
  with none would emit an element with nothing in it -- and an empty region on
  a page looks exactly like a component that failed to render, which is the one
  reading a reader cannot act on. The task asks for a compile-time or
  render-time error instead; this file pins the render-time one, in both the
  `nil` and the blank-string shapes, because a caller that has learned the
  attribute is required reaches for `""` next.
  """
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias LagrangeWeb.Shell.State

  defp draw(view, extra \\ %{}) do
    render_component(&State.state_indicator/1, Map.merge(%{view: view}, extra))
  end

  defp indicator(html),
    do: html |> LazyHTML.from_fragment() |> LazyHTML.query("[data-studio-state]")

  defp state_of(html), do: html |> indicator() |> LazyHTML.attribute("data-state") |> List.first()

  defp words(html), do: html |> indicator() |> LazyHTML.text() |> String.trim()

  describe "the five states" do
    @tag subject: "LagrangeWeb.Shell.State/renders-own-words-own-data"
    test "each renders its own words and its own data-state" do
      rendered =
        Map.new(State.states(), fn
          :unavailable ->
            {:unavailable, draw(State.unavailable("the mechanism did not answer"))}

          state ->
            {state, draw(State.determinate(state))}
        end)

      for {state, html} <- rendered do
        assert state_of(html) == to_string(state),
               "#{inspect(state)} rendered data-state #{inspect(state_of(html))}"

        assert words(html) != "",
               """
               #{inspect(state)} rendered no words at all.

               `studio/FR-162` requires the distinction as TEXT as well as as an
               attribute. An element carrying only `data-state` is legible to
               this suite and to nothing else.
               """
      end

      spoken = Enum.map(State.states(), &words(rendered[&1]))

      assert Enum.uniq(spoken) == spoken,
             """
             Two of the five states say the same thing: #{inspect(spoken)}

             `data-state` being distinct is what a test can read. `FR-003` is
             about what a person can read, and colour is explicitly not allowed
             to be the difference.
             """
    end

    @tag subject: "LagrangeWeb.Shell.State/state-element-callers-own-hook"
    test "the state is on the element, and so is the caller's own hook" do
      html =
        draw(State.determinate(:in_progress), %{
          :"data-part" => "tool-status",
          :"data-status" => "invoked"
        })

      assert html =~ ~s(data-part="tool-status")
      assert html =~ ~s(data-status="invoked")
      assert state_of(html) == "in_progress"
    end

    @tag subject: "LagrangeWeb.Shell.State/caller-needs-block-gets-words"
    test "a caller that needs a block gets one, and the words survive the tag" do
      html = draw(State.determinate(:partial), %{tag: "p"})

      assert html =~ "<p"
      assert words(html) == "Partial"
    end
  end

  describe "unavailable requires a stated reason" do
    @tag subject: "LagrangeWeb.Shell.State/reason-what-rendered"
    test "the reason is what is rendered" do
      html = State.unavailable("This organization has no sandbox for it.") |> draw()

      assert words(html) == "This organization has no sandbox for it."
      assert state_of(html) == "unavailable"
    end

    @tag subject: "LagrangeWeb.Shell.State/no-reason-render-time-error"
    test "no reason is a render-time error rather than an empty region" do
      assert_raise ArgumentError, ~r/no stated reason/, fn ->
        draw(%{state: :unavailable, label: nil, reason: nil})
      end
    end

    @tag subject: "LagrangeWeb.Shell.State/blank-reason-same-error-because"
    test "a blank reason is the same error, because it is the same empty region" do
      for blank <- ["", "   ", "\n"] do
        assert_raise ArgumentError, ~r/no stated reason/, fn ->
          draw(%{state: :unavailable, label: nil, reason: blank})
        end
      end
    end

    @tag subject: "LagrangeWeb.Shell.State/label-not-substitute-reason"
    test "a label is not a substitute for a reason" do
      # The shape a caller reaches for after learning `reason` is required and
      # deciding the words are the same thing. They are not: the component would
      # then render an unavailability whose cause it never stated.
      assert_raise ArgumentError, ~r/no stated reason/, fn ->
        draw(%{state: :unavailable, label: "Unknown", reason: nil})
      end
    end
  end

  describe "the vocabulary refuses what it cannot mean" do
    @tag subject: "LagrangeWeb.Shell.State/reason-determinate-state-rejected"
    test "a reason on a determinate state is rejected" do
      assert_raise ArgumentError, ~r/belongs to `:unavailable`/, fn ->
        draw(%{state: :terminal_failure, label: "Failed", reason: "because"})
      end
    end

    @tag subject: "LagrangeWeb.Shell.State/sixth-state-rejected"
    test "a sixth state is rejected" do
      assert_raise ArgumentError, ~r/not one of the Studio surface's five states/, fn ->
        draw(%{state: :nearly, label: "Nearly", reason: nil})
      end
    end

    @tag subject: "LagrangeWeb.Shell.State/value-surface-not-declare-rejected"
    test "a value a surface does not declare is rejected where it is looked up" do
      assert_raise ArgumentError, ~r/does not declare/, fn ->
        State.view(:sandbox, :hibernating)
      end
    end
  end

  describe "every surface renders every value it declares" do
    # ⚠️ The claim `AxonnWeb.Browser.StateCompletenessTest` cannot make. That
    # file checks the declared SET against the module that defines what the
    # surface can be handed; this one checks that each member of the set
    # actually renders, which needs one render per value and no browser.
    for {surface, table} <- LagrangeWeb.Shell.State.surfaces() do
      @surface surface
      @values Map.keys(table)

      @tag subject:
             "LagrangeWeb.Shell.State/renders-declared-values/#{surface}-#{map_size(table)}"
      test "#{surface} renders all #{map_size(table)} of its declared values" do
        rendered = Map.new(@values, fn value -> {value, draw(State.view(@surface, value))} end)

        for {value, html} <- rendered do
          assert state_of(html) in Enum.map(State.states(), &to_string/1),
                 "#{inspect(@surface)}/#{inspect(value)} rendered data-state #{inspect(state_of(html))}"

          assert words(html) != "",
                 "#{inspect(@surface)}/#{inspect(value)} rendered an empty region"
        end

        spoken = Enum.map(@values, &words(rendered[&1]))

        assert Enum.uniq(spoken) == spoken,
               """
               Two of #{inspect(@surface)}'s values say the same thing:

                 #{inspect(Map.new(@values, &{&1, words(rendered[&1])}))}

               A surface whose two values are indistinguishable in words has
               lost the distinction for every reader who cannot see the
               attribute -- which is all of them.
               """
      end
    end
  end

  describe "the compact presentation (studio/FR-162)" do
    defp compact(view, extra \\ %{}) do
      render_component(
        &State.state_compact/1,
        Map.merge(%{id: "session-1-state", view: view}, extra)
      )
    end

    @tag subject: "LagrangeWeb.Shell.State/carries-states-words-accessible-name"
    test "carries the state's words as the accessible name and lays none of them out" do
      html = compact(State.determinate(:in_progress))

      # `sr-only` is the whole distinction: the words are in the accessible
      # name and out of the layout. Asserting `refute html =~ "Running"` would
      # be asserting the requirement's OPPOSITE -- removing the information is
      # what `studio/FR-162` forbids.
      assert words(html) == words(draw(State.determinate(:in_progress)))
      assert html =~ ~s(class="sr-only")
    end

    @tag subject: "LagrangeWeb.Shell.State/reveals-words-hover-focus-mechanism"
    test "reveals the words on hover and on focus, by a mechanism a keyboard can reach" do
      document = LazyHTML.from_fragment(compact(State.determinate(:terminal_failure)))

      # `title` would satisfy hover alone. The tooltip is what carries focus,
      # and `tabindex="0"` is what lets focus arrive at all.
      trigger = LazyHTML.query(document, "[data-part='trigger']")

      assert ["0"] = LazyHTML.attribute(trigger, "tabindex")
      assert 1 == Enum.count(LazyHTML.query(document, "[data-component='tooltip']"))

      content = LazyHTML.query(document, "[data-part='content']")

      assert LazyHTML.text(content) |> String.trim() ==
               words(draw(State.determinate(:terminal_failure)))
    end

    @tag subject: "LagrangeWeb.Shell.State/two-states-colour-stay-apart"
    test "two states of one colour stay apart without colour" do
      # ⚠️ The pair `state.ex`'s moduledoc names: the sandbox's `:running` and
      # `:stopped` are both `:terminal_success`, so they share a fill AND a
      # glyph. The words are the only channel that separates them, which is
      # the whole reason `words="hidden"` hides them rather than dropping them.
      running = compact(State.view(:sandbox, :running))
      stopped = compact(State.view(:sandbox, :stopped))

      assert state_of(running) == state_of(stopped)
      assert words(running) != words(stopped)

      # And the compact form keeps them, in the place a reader who cannot
      # perceive colour actually reads.
      assert words(running) =~ "Running"
      assert words(stopped) =~ "Stopped"

      # The glyph is the second non-colour channel, and it does its work on the
      # pair that does NOT share a state.
      glyphs = fn html ->
        html
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("[data-studio-state] [class*='lucide-']")
        |> LazyHTML.attribute("class")
      end

      assert glyphs.(compact(State.determinate(:in_progress))) !=
               glyphs.(compact(State.determinate(:terminal_failure)))
    end

    @tag subject: "LagrangeWeb.Shell.State/says-exactly-what-full-presentation"
    test "says exactly what the full presentation says, for every state" do
      for state <- State.states() do
        view =
          if state == :unavailable,
            do: State.unavailable("the mechanism did not answer"),
            else: State.determinate(state)

        assert words(compact(view)) == words(draw(view)),
               "#{inspect(state)} reads differently compact than it does in full"

        assert state_of(compact(view)) == state_of(draw(view))
      end
    end
  end
end
