defmodule LagrangeWeb.Shell.PlanTest do
  @moduledoc """
  The pinned plan, and where its ticks come from (`studio/FR-041`).

  ## What is under test

  `checklist/1` is a **reading** of a run's events, so it is tested as one:
  hand-built event lists in, a checklist or `nil` out. There is no socket, no
  database and no browser here, because none of the three participates in the
  derivation -- what they would add is delivery, and delivery is covered where
  the surface is rendered.

  The property in the middle of the file is the requirement's sharp edge.
  `FR-041` allows the platform to derive what it honestly can from a run's own
  progression and forbids it to say which item is being worked on: that is a
  fact only the agent has. A rule that guessed would be wrong on every run that
  does not go in a straight line, and it would be wrong in the one place a
  reader goes to find out where a run has got to. So the fallback path is
  checked against arbitrary plans, not against a fixture that happens not to
  provoke it.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  import Phoenix.LiveViewTest

  alias LagrangeWeb.Shell.Plan

  describe "the agent's own report (`studio/FR-041/S2`)" do
    @tag subject: "LagrangeWeb.Shell.Plan/todowrite-list-taken-whole-own"
    test "a TodoWrite list is taken whole, with its own statuses" do
      checklist =
        Plan.checklist([
          todo_write([
            %{"content" => "read the module", "status" => "completed"},
            %{"content" => "write the test", "status" => "completed"},
            %{"content" => "run the suite", "status" => "in_progress"},
            %{"content" => "fix what it says", "status" => "pending"},
            %{"content" => "push", "status" => "pending"}
          ])
        ])

      assert checklist.reported?
      assert checklist.done == 2
      assert checklist.total == 5

      assert Enum.map(checklist.items, & &1.status) ==
               [:done, :done, :active, :pending, :pending]
    end

    @tag subject: "LagrangeWeb.Shell.Plan/last-list-wins-outright-rather"
    test "the last list wins outright, rather than merging with the one before" do
      # The first list carries an item the second does not.
      checklist =
        Plan.checklist([
          todo_write([
            %{"content" => "abandoned", "status" => "pending"},
            %{"content" => "kept", "status" => "pending"}
          ]),
          todo_write([%{"content" => "kept", "status" => "completed"}])
        ])

      assert Enum.map(checklist.items, & &1.text) == ["kept"]
      assert checklist.done == 1
      assert checklist.total == 1
    end

    @tag subject: "LagrangeWeb.Shell.Plan/malformed-rewrite-not-blank-list"
    test "a malformed rewrite does not blank the list a reader is watching" do
      checklist =
        Plan.checklist([
          todo_write([%{"content" => "kept", "status" => "completed"}]),
          todo_write("not a list at all")
        ])

      assert Enum.map(checklist.items, & &1.text) == ["kept"]
      assert checklist.reported?
    end
  end

  describe "the platform's fallback (`studio/FR-041/S3`)" do
    @tag subject: "LagrangeWeb.Shell.Plan/stages-left-behind-ticked-current"
    test "stages left behind are ticked and the current one is not" do
      checklist =
        Plan.checklist([
          plan("stage-1", ["state the problem", "state the shape"]),
          plan("stage-2", ["write it", "check it"])
        ])

      refute checklist.reported?

      assert Enum.map(checklist.items, &{&1.text, &1.status}) == [
               {"state the problem", :done},
               {"state the shape", :done},
               {"write it", :pending},
               {"check it", :pending}
             ]

      assert checklist.done == 2
      assert checklist.total == 4
    end

    @tag subject: "LagrangeWeb.Shell.Plan/re-emitted-plan-updates-stage"
    test "a re-emitted plan updates its stage in place rather than moving it" do
      # `Lagrange.Engine.Roles.Base.ensure_plan/1` re-emits on every attempt at an open stage. If the
      # re-emission moved stage-1 to the end, the run would appear to have gone
      # backwards -- the stage it finished first would be the one still open.
      checklist =
        Plan.checklist([
          plan("stage-1", ["first"]),
          plan("stage-2", ["second"]),
          plan("stage-1", ["first, restated"])
        ])

      assert Enum.map(checklist.items, &{&1.text, &1.status}) == [
               {"first, restated", :done},
               {"second", :pending}
             ]
    end

    @tag subject: "LagrangeWeb.Shell.Plan/coders-files-steps-too-stepless"
    test "the Coder's `files` are steps too, and a stepless plan contributes none" do
      checklist =
        Plan.checklist([
          plan("stage-1", nil, ["lib/lagrange/studio.ex"]),
          plan("stage-2", nil, nil),
          plan("stage-3", [%{"summary" => "ship it"}])
        ])

      assert Enum.map(checklist.items, & &1.text) == ["lib/lagrange/studio.ex", "ship it"]
    end

    # ⚠️ `narrate-the-wait` D1: a stage's waiting lines ride inside the very map
    # this checklist is read from, and they are safe there only because
    # `steps/1` reads `"steps"` and `"files"` and skips everything else. That
    # skip is asserted here rather than trusted, because the day it stops being
    # true the pin starts listing sentences nobody can tick.
    @tag subject: "LagrangeWeb.Shell.Plan/waiting-lines-riding-same-plan"
    test "waiting lines riding in the same plan leave the checklist untouched" do
      steps = [%{"summary" => "read the brief"}, %{"summary" => "write it down"}]

      without = Plan.checklist([plan("stage-1", steps)])

      with_lines =
        Plan.checklist([
          plan("stage-1", steps, nil, [
            "Reading the brief",
            "Writing it down",
            "Reading it back"
          ])
        ])

      # Two plans that both yielded `nil` would be equal too.
      refute is_nil(without)
      assert with_lines == without
    end

    @tag subject: "LagrangeWeb.Shell.Plan/no-plan-however-shaped-makes"
    property "no plan, however shaped, makes the fallback claim an item is being worked on" do
      check all(
              stages <-
                list_of(
                  list_of(
                    one_of([
                      string(:alphanumeric, min_length: 1),
                      constant(""),
                      fixed_map(%{"summary" => string(:alphanumeric, min_length: 1)}),
                      constant(%{"no" => "sentence"}),
                      integer()
                    ]),
                    max_length: 4
                  ),
                  min_length: 1,
                  max_length: 4
                )
            ) do
        events =
          stages
          |> Enum.with_index()
          |> Enum.map(fn {steps, index} -> plan("stage-#{index}", steps) end)

        case Plan.checklist(events) do
          nil ->
            # Every plan was stepless, which `FR-041/S4` requires to draw
            # nothing. Vacuous for the property and correct for the spec.
            assert true

          checklist ->
            refute Enum.any?(checklist.items, &(&1.status == :active)),
                   """
                   `studio/FR-041`: the fallback marked an item as being worked
                   on. Which item a run is on is a fact only the run has; the
                   platform knows which stage it is in and nothing finer.

                   #{inspect(checklist.items)}
                   """

            refute checklist.reported?
        end
      end
    end
  end

  describe "no plan, no pin (`studio/FR-041/S4`)" do
    @tag subject: "LagrangeWeb.Shell.Plan/event-list-no-plan-yields"
    test "an event list with no plan in it yields nil, not an empty checklist" do
      assert Plan.checklist([]) == nil

      assert Plan.checklist([
               %{kind: :model_output, payload: %{"text" => "thinking"}},
               %{kind: :tool_call, payload: %{"name" => "Read", "status" => "ok"}}
             ]) == nil
    end

    # ⚠️ This asserted `nil` until `studio/FR-187/S3`. `FR-041/S4` is about a
    # session where *no run has stated a plan*; a run whose plan this module
    # cannot read HAS stated one, and drawing nothing for it is the silence
    # `FR-187` names — indistinguishable, to the person reporting it, from a
    # run that planned nothing. The two facts now have two surfaces.
    @tag subject: "LagrangeWeb.Shell.Plan/plan-whose-step-unreadable-unrecognised"
    test "a plan whose every step is unreadable is an unrecognised plan, not an absent one" do
      checklist = Plan.checklist([plan("stage-1", ["", "   ", 7])])

      refute is_nil(checklist)
      refute checklist.laid_out?

      # And a plan map that is EMPTY is still nothing: there is no shape there
      # to have failed to recognise.
      assert Plan.checklist([%{kind: :plan, stage_id: "stage-1", payload: %{"plan" => %{}}}]) ==
               nil
    end

    @tag subject: "LagrangeWeb.Shell.Plan/panel-renders-nothing-there-no"
    test "the panel renders nothing at all when there is no checklist" do
      # Not "renders an empty panel a style rule hides": nothing. A panel whose
      # absence is a CSS class is a panel that exists in the accessibility tree.
      assert render_component(&Plan.plan_pin/1, checklist: nil) |> String.trim() == ""
    end
  end

  describe "the pin reports and cannot be told otherwise (`studio/FR-041/S2`, `/S5`)" do
    @tag subject: "LagrangeWeb.Shell.Plan/count-marks-say-what-reported"
    test "the count and the marks say what was reported" do
      html =
        render_component(&Plan.plan_pin/1,
          checklist:
            Plan.checklist([
              todo_write([
                %{"content" => "one", "status" => "completed"},
                %{"content" => "two", "status" => "completed"},
                %{"content" => "three", "status" => "pending"},
                %{"content" => "four", "status" => "pending"},
                %{"content" => "five", "status" => "pending"}
              ])
            ])
        )

      assert html |> query("[data-part='plan-count']") |> LazyHTML.text() =~ "2/5"

      marks = html |> query("[data-part='plan-mark']") |> LazyHTML.attribute("aria-checked")
      assert marks == ~w(true true false false false)

      # `/S5`. Nothing here is a control a reader can change: no form, no
      # enabled checkbox, no click binding on an item.
      assert html |> query("[data-part='plan-items'] input") |> LazyHTML.to_tree() == []
      assert html |> query("[data-part='plan-item'] [phx-click]") |> LazyHTML.to_tree() == []

      for disabled <-
            html |> query("[data-part='plan-mark']") |> LazyHTML.attribute("aria-disabled") do
        assert disabled == "true"
      end
    end

    @tag subject: "LagrangeWeb.Shell.Plan/derived-count-says-derived-reported"
    test "a derived count says it is derived, and a reported one does not" do
      derived =
        render_component(&Plan.plan_pin/1,
          checklist: Plan.checklist([plan("stage-1", ["write it"])])
        )

      reported =
        render_component(&Plan.plan_pin/1,
          checklist:
            Plan.checklist([todo_write([%{"content" => "write it", "status" => "pending"}])])
        )

      assert derived |> query("[data-part='plan']") |> LazyHTML.attribute("data-plan-reported") ==
               ["false"]

      assert derived |> query("[data-part='plan-derived']") |> LazyHTML.text() =~ "derived"

      assert reported |> query("[data-part='plan']") |> LazyHTML.attribute("data-plan-reported") ==
               ["true"]

      assert reported |> query("[data-part='plan-derived']") |> LazyHTML.to_tree() == []
    end
  end

  describe "the list is resizable by its bottom edge" do
    @tag subject: "LagrangeWeb.Shell.Plan/block-end-separator-drives-lists"
    test "a block-end separator drives the list's height property" do
      html =
        render_component(&Plan.plan_pin/1,
          checklist: Plan.checklist([todo_write([%{"content" => "one", "status" => "pending"}])])
        )

      handle = query(html, "[data-part='plan-resize']")

      assert LazyHTML.attribute(handle, "phx-hook") == [
               "LagrangeWeb.Shell.ResizeHandle.PanelResize"
             ]

      assert LazyHTML.attribute(handle, "role") == ["separator"]
      assert LazyHTML.attribute(handle, "aria-orientation") == ["horizontal"]
      assert LazyHTML.attribute(handle, "data-edge") == ["block-end"]
      assert LazyHTML.attribute(handle, "data-property") == ["--ax-plan-h"]
      assert LazyHTML.attribute(handle, "data-target") == ["studio-plan-list"]

      assert html |> query("#studio-plan-list [data-part='plan-items']") |> Enum.count() == 1
    end
  end

  defp todo_write(todos) do
    %{
      kind: :tool_call,
      payload: %{"name" => "TodoWrite", "input" => %{"todos" => todos}}
    }
  end

  defp plan(stage_id, steps, files \\ nil, waiting \\ nil) do
    inner =
      %{}
      |> put_present("steps", steps)
      |> put_present("files", files)
      |> put_present("waiting", waiting)

    %{kind: :plan, stage_id: stage_id, payload: %{"plan" => inner}}
  end

  defp put_present(map, _key, nil), do: map
  defp put_present(map, key, value), do: Map.put(map, key, value)

  defp query(html, selector),
    do: html |> LazyHTML.from_fragment() |> LazyHTML.query(selector)
end
