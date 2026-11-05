defmodule LagrangeWeb.Shell.Plan do
  @moduledoc """
  The agent's plan, lifted out of the feed and pinned above it.

  ## Why a plan is not just another transcript row

  A `:plan` event is drawn in the transcript like everything else, and that is
  the wrong place for it to live. Every other row answers *what happened*; a
  plan answers *what is going to happen*, which means its value is entirely in
  being visible while the rest of the feed moves past it. Scrolled out of
  view, a checklist is a paragraph someone wrote once. Pinned, it is the only
  thing on the surface that says how much of the work is left.

  So this module extracts it and the product's chat docks it
  above the scroller, outside the box that scrolls.

  ## Two sources, and only one of them is the agent checking its own work

  `checklist/1` prefers the agent's **own** ticking and falls back to the
  platform's.

    * **`TodoWrite`.** The delegated harness maintains a todo list and rewrites
      it whole on every change, each item carrying `pending`, `in_progress` or
      `completed`. That is literally the agent checking its own plan, so the
      LAST such call wins outright -- an earlier list is a superseded draft,
      not a second plan, and merging them would resurrect items the agent has
      since dropped.
    * **`:plan` events.** Every role states a plan before it works
      (`Lagrange.Engine.Roles.Base.ensure_plan/1`), keyed by `{run_id,
      stage_id}`. Those steps are real and the ORDER is real; per-step
      progress is not, because nothing in the pipeline reports it. What the
      platform does know is which stage the run is in, so a stage whose plan
      has been superseded by a later stage's is finished and its steps are
      ticked; the current stage's are not.

  ⚠️ The fallback never marks a step `:active`: only the agent knows which
  step it is on, and guessing from position is wrong on most runs. An
  unticked step means *not reported done*, nothing more.

  ## What this module does not do

  It does not write anything and it does not ask the agent for anything. The
  checklist is a **reading** of events already in PostgreSQL, recomputed from
  them on every change, so a reload and a live update produce the same list
  from the same rows.
  """
  @moduledoc tier: :public
  use Phoenix.Component
  use Gettext, backend: LagrangeWeb.Gettext

  import LagrangeWeb.Shell.CoreComponents, only: [icon: 1]

  alias LagrangeWeb.Shell.ResizeHandle
  alias LagrangeWeb.Shell.Type
  alias LagrangeWeb.Shell.UI.Collapsible
  alias LagrangeWeb.Shell.UI.Progress
  alias LagrangeWeb.Shell.UI.ScrollArea

  @type item :: %{text: String.t(), status: :pending | :active | :done}

  @type checklist :: %{
          items: [item()],
          done: non_neg_integer(),
          total: pos_integer(),
          reported?: boolean(),
          laid_out?: boolean()
        }

  @doc """
  The pinned checklist for a run's events, or `nil` when there is no plan.

  `nil` rather than an empty checklist: a conversation with no plan yet must
  draw no panel at all, and a panel that renders itself away is a panel whose
  absence is a style rule.
  """
  @spec checklist([map()]) :: checklist() | nil
  def checklist(events) when is_list(events), do: events |> fold(new()) |> read()

  def checklist(_other), do: nil

  @typedoc """
  What `checklist/1` reads off a feed, held so that the feed need not be read
  again: the last readable to-do list, and each stage's latest plan in the
  order the stages first planned.
  """
  @opaque state :: {[item()], [term()], %{optional(term()) => map()}}

  @doc "Nothing read yet: the state `fold/2` starts from."
  @spec new() :: state()
  def new, do: {[], [], %{}}

  @doc """
  Steps `state` forward over `events`, which arrive after everything it has
  already read. `read(fold(later, fold(earlier, new())))` is
  `checklist(earlier ++ later)`, so a live run reads each event once.
  """
  @spec fold([map()], state()) :: state()
  def fold(events, state) when is_list(events), do: Enum.reduce(events, state, &step/2)

  @doc "The checklist `state` holds, as `checklist/1` answers it."
  @spec read(state()) :: checklist() | nil
  def read({[], order, plans}), do: from_plans(Enum.reverse(order), plans)
  def read({items, _order, _plans}), do: tally(items, true)

  # ⚠️ The last *readable* to-do list wins: a call with an unreadable payload
  # is skipped, so a malformed rewrite never blanks a checklist being watched.
  defp step(event, {latest, order, plans}) do
    latest =
      case todos(event) do
        [] -> latest
        items -> items
      end

    {order, plans} = plan_step(event, order, plans)
    {latest, order, plans}
  end

  # One entry per stage, in first-arrival order, holding that stage's latest
  # plan. ⚠️ A re-emitted plan updates its stage in place, not at the end,
  # hence the key list beside the map (newest-first, reversed on read).
  defp plan_step(%{kind: :plan, stage_id: stage_id, payload: payload}, order, plans) do
    order = if Map.has_key?(plans, stage_id), do: order, else: [stage_id | order]
    {order, Map.put(plans, stage_id, payload)}
  end

  defp plan_step(_other, order, plans), do: {order, plans}

  # --- the agent's own list --------------------------------------------------

  defp todos(%{kind: :tool_call, payload: payload}) do
    with name when is_binary(name) <- field(payload, "name"),
         "todowrite" <- String.downcase(name),
         input when is_map(input) <- field(payload, "input"),
         todos when is_list(todos) <- field(input, "todos") do
      todos |> Enum.map(&todo_item/1) |> Enum.reject(&is_nil/1)
    else
      _not_a_todo_write -> []
    end
  end

  defp todos(_event), do: []

  defp todo_item(todo) when is_map(todo) do
    # `content` is the harness's key; `activeForm` is the same item phrased as
    # a present participle and is what it shows while the item is running.
    # Either is a sentence a person can read, so either will do and neither is
    # invented here.
    case text(field(todo, "content") || field(todo, "activeForm")) do
      nil -> nil
      text -> %{text: text, status: todo_status(field(todo, "status"))}
    end
  end

  defp todo_item(_other), do: nil

  defp todo_status("completed"), do: :done
  defp todo_status("in_progress"), do: :active
  defp todo_status(_pending), do: :pending

  # --- the platform's fallback -----------------------------------------------

  # The stages' latest plans in the order the stages first planned, folded by
  # `plan_step/3`.
  defp from_plans(order, plans) do
    case Enum.map(order, &plans[&1]) do
      [] -> nil
      staged -> laid_out(staged)
    end
  end

  # A plan this module cannot lay out says so in a line of its own, instead of
  # rendering as the run having planned nothing: that is a reportable defect.
  #
  # ⚠️ The sentence is the LAST resort and not a fallback the reader can reach
  # by accident: it is drawn only when a plan map exists, is not empty, and
  # yielded no readable line. A run with no plan still draws no pin at all.
  defp laid_out(staged) do
    case stage_items(staged) do
      [] ->
        if Enum.any?(staged, &planned?/1) do
          tally([%{text: unrecognised(), status: :pending}], false, false)
        else
          nil
        end

      items ->
        tally(items, false)
    end
  end

  # Every stage but the last is behind us, so its steps are done. The last one
  # is the stage being worked, and its steps are open -- see the moduledoc for
  # why none of them is marked `:active`.
  defp stage_items(staged) do
    last = length(staged) - 1

    staged
    |> Enum.with_index()
    |> Enum.flat_map(fn {payload, index} ->
      status = if index < last, do: :done, else: :pending

      payload |> steps() |> Enum.map(&%{text: &1, status: status})
    end)
  end

  # Every shape a role's plan contract offers, in declared order: `approach`
  # first, then whichever list that role keeps its work in.
  #
  # ⚠️ Every shape, not `steps` alone: a Designer and a Planner keep no
  # `steps`, and with no plan row in the transcript a missed shape empties
  # the pin.
  #
  # ⚠️ Not `waiting`: the waiting slot already draws those lines
  # (`Transcript.Presenter.waiting_lines/1`). Not `questions`, nor the settle
  # pass's `decision`/`from`: asked or decided, not worked.
  #
  # ⚠️ A new role's plan keys must be added here; otherwise its plans render
  # as the unrecognised-plan sentence.
  @plan_keys ~w(approach steps files surfaces checks)
  @not_work ~w(questions summary waiting decision from)

  @doc """
  The plan keys this module lays out.

  Public so a role's plan contract can be checked against it: a role whose
  contract names none of these reaches the pin as an unrecognised plan on
  every run.
  """
  @spec readable_keys() :: [String.t()]
  def readable_keys, do: @plan_keys

  defp unrecognised, do: gettext("This run made a plan in a shape we could not lay out.")

  defp steps(payload) do
    plan = field(payload, "plan")

    @plan_keys
    |> Enum.flat_map(&list(plan, &1))
    |> Enum.map(&step_text/1)
    |> Enum.reject(&is_nil/1)
  end

  # Whether anything in this payload was a plan at all. A payload with no
  # `plan` map is not an unrecognised plan -- it is not a plan -- and only the
  # first of those is a thing to say on the surface.
  defp planned?(payload) do
    case field(payload, "plan") do
      plan when is_map(plan) -> plan |> Map.keys() |> Enum.any?(&(to_string(&1) not in @not_work))
      _absent -> false
    end
  end

  # ⚠️ A scalar counts as a list of one. `approach` is declared as a sentence by
  # every contract that has it, and a reader that only accepted lists would
  # skip the one key four of the five roles always write.
  defp list(plan, key) when is_map(plan) do
    case field(plan, key) do
      values when is_list(values) -> values
      value when is_binary(value) -> [value]
      _absent -> []
    end
  end

  defp list(_plan, _key), do: []

  # A step is a sentence, or a map that has one in it. The Planner's `execute`
  # produces `%{"key" => _, "label" => _, "detail" => _, "plan_items" => _}`
  # (`agents/FR-332`; older runs: `"summary"`); its `plan`
  # produces bare strings. Anything with no readable sentence is dropped --
  # `inspect/1` on a step map is the blob this whole cycle is removing from the
  # surface.
  defp step_text(step) when is_binary(step), do: text(step)

  defp step_text(step) when is_map(step) do
    text(
      field(step, "label") || field(step, "summary") || field(step, "description") ||
        field(step, "content")
    )
  end

  defp step_text(_other), do: nil

  # --- shared ----------------------------------------------------------------

  defp tally(items, reported?), do: tally(items, reported?, true)

  defp tally([], _reported?, _laid_out?), do: nil

  defp tally(items, reported?, laid_out?) do
    %{
      items: items,
      done: Enum.count(items, &(&1.status == :done)),
      total: length(items),
      reported?: reported?,
      laid_out?: laid_out?
    }
  end

  defp text(value) when is_binary(value) do
    case String.trim(value) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp text(_other), do: nil

  # String keys off the wire, atom keys from `Lagrange.Engine.Port.Fake`. The same
  # reader `LagrangeWeb.Shell.Transcript` uses, for the same reason.
  defp field(payload, key) when is_map(payload) do
    Map.get(payload, key) || Map.get(payload, safe_atom(key))
  end

  defp field(_payload, _key), do: nil

  # ⚠️ `to_existing_atom`, never `to_atom`. The keys are literals in this
  # module, never payload-chosen, so the rescue is unreachable in practice.
  defp safe_atom(key) do
    String.to_existing_atom(key)
  rescue
    ArgumentError -> nil
  end

  @doc """
  The pinned plan panel. Draws nothing when `checklist` is `nil`.
  """
  attr(:checklist, :map, default: nil, doc: "`checklist/1`'s result, or `nil`.")

  def plan_pin(assigns) do
    ~H"""
    <%!-- ⚠️ `data-part="plan"` sits on a wrapper, never on the collapsible:
          the vendored root writes its own `data-part` first, and a duplicate
          attribute is silently dropped. The wrapper is the flex child. --%>
    <div
      :if={@checklist}
      data-part="plan"
      data-plan-reported={to_string(@checklist.reported?)}
      data-plan-shape={if @checklist.laid_out?, do: "laid-out", else: "unrecognised"}
      class="shrink-0"
    >
      <%!-- No fill: the pin sits on the chat column's own ground, so it
            reads as part of the column rather than a slab stopped short of
            the workspace's edge. --%>
      <Collapsible.collapsible
        id="studio-plan"
        class="group block px-ax-200 py-ax-100"
        open
      >
        <Collapsible.collapsible_trigger
          id="studio-plan-trigger"
          class="ax-focus flex w-full items-center gap-ax-100 rounded-sm"
        >
          <span data-part="plan-title" class={"shrink-0 #{Type.at(:label)} text-foreground"}>
            {gettext("Plan")}
          </span>
          <%!-- The bar is the glanceable half and the count is the exact one.
              Both, because "most of the way through" and "6 of 7" are
              different questions and a reader watching a run asks each of them
              at different moments. --%>
          <%!-- ⚠️ No bar and no count for a plan that was not laid out: "0/1"
                would claim progress on a plan nobody could read. The pin
                itself still draws. --%>
          <Progress.progress
            :if={@checklist.laid_out?}
            data-part="plan-progress"
            value={percent(@checklist)}
            class="min-w-0 flex-1"
            aria-label={gettext("Plan progress")}
          />
          <span
            :if={@checklist.laid_out?}
            data-part="plan-count"
            class={"shrink-0 tabular-nums #{Type.at(:annotation)} text-muted-foreground"}
          >
            {@checklist.done}/{@checklist.total}
          </span>
          <%!-- When the ticking is derived from stage progression rather than
              reported by the agent, the panel says so to the reader. --%>
          <span
            :if={@checklist.laid_out? and not @checklist.reported?}
            data-part="plan-derived"
            title={
              gettext(
                "No per-item completion was reported. Progress is derived from the run's own stage progression."
              )
            }
            class={"shrink-0 #{Type.at(:annotation)} text-muted-foreground"}
          >
            {gettext("derived")}
          </span>
          <span class="contents text-muted-foreground">
            <.icon
              name="lucide-chevron-down"
              class="ax-transition size-4 shrink-0 group-data-[state=open]:rotate-180"
            />
          </span>
        </Collapsible.collapsible_trigger>
        <Collapsible.collapsible_content id="studio-plan-content">
          <%!-- `role="list"` of checkboxes and not a `<form>`: this is a
              REPORT. The agent owns the ticking, so a control a person could
              toggle would be a control whose state the next event overwrites
              -- a lie the surface tells once per rewrite. `aria-disabled`
              rather than `disabled` so the items stay reachable to a screen
              reader walking the list. --%>
          <%!-- Open steps take `text-foreground` at `:annotation` size: at
              `:prose` the pin crowds the transcript out of a 288px column, so
              legibility comes from colour and `leading-snug` rather than from
              size. A finished step recedes by colour alone; a strike through
              every line of a long list is the noisiest thing on it. The mark
              is an outline with a `positive`
              tick rather than an accent fill, so a finished list reads as done
              instead of as a column of blue. --%>
          <%!-- ⚠️ The list scrolls inside a viewport-relative ceiling (35dvh by
              default); uncapped, a long plan in a `shrink-0` pin squeezes the
              transcript and composer to nothing.

              `flex-col` on each box down to the kit's `h-full` viewport lets
              it shrink: a scrolling flex item's minimum height is zero. --%>
          <%!-- The plan container resizes vertically. The ceiling is
              `ax-plan-height` (`app.css`), which
              clamps `--ax-plan-h`; the handle below writes that property on
              THIS box through `.PanelResize`, and `.ClientState` replays it
              after a patch and a rejoin, like the rail's width. It is a
              ceiling, not a height: a short plan still draws only as tall as
              its steps. --%>
          <div
            id="studio-plan-list"
            data-part="plan-list"
            class="ax-plan-height mt-ax-100 flex flex-col"
          >
            <ScrollArea.scroll_area data-part="plan-scroll" class="flex min-h-0 flex-col">
              <ul data-part="plan-items" class="flex flex-col gap-ax-85 pb-ax-50">
                <li
                  :for={{item, index} <- Enum.with_index(@checklist.items)}
                  id={"studio-plan-item-#{index}"}
                  data-part="plan-item"
                  data-status={item.status}
                  class={[
                    "ax-transition flex items-start gap-ax-100",
                    Type.at(:annotation),
                    "leading-snug",
                    item.status == :done && "text-muted-foreground/70",
                    item.status != :done && "text-foreground"
                  ]}
                >
                  <span
                    data-part="plan-mark"
                    role="checkbox"
                    aria-checked={to_string(item.status == :done)}
                    aria-disabled="true"
                    class="ax-transition mt-px flex size-3.5 shrink-0 items-center justify-center rounded-sm border border-input bg-transparent data-[status=active]:border-foreground data-[status=done]:border-border text-on-positive"
                    data-status={item.status}
                  >
                    <.icon
                      :if={item.status == :done}
                      name="lucide-check"
                      class="size-3"
                    />
                  </span>
                  <span data-part="plan-item-text" class="min-w-0 break-words">{item.text}</span>
                </li>
              </ul>
            </ScrollArea.scroll_area>
          </div>
          <%!-- The drag edge, `ResizeHandle.resize_handle/1`. Hit area 12px over the pin's bottom padding, and a
              short grip so the edge is findable before it is hovered. --%>
          <ResizeHandle.resize_handle
            id="studio-plan-resize"
            data-part="plan-resize"
            target="studio-plan-list"
            property="--ax-plan-h"
            edge="block-end"
            orientation="horizontal"
            label={gettext("Resize the plan")}
            class={[
              "group/resize relative -mx-ax-200 -mb-ax-100 flex h-ax-200 cursor-row-resize touch-none select-none items-center justify-center",
              "after:absolute after:inset-x-0 after:top-1/2 after:h-px after:-translate-y-1/2",
              "after:bg-transparent after:transition-colors after:content-['']",
              "hover:after:bg-border data-[dragging]:after:bg-ring",
              "focus-visible:after:bg-ring focus-visible:outline-none"
            ]}
          >
            <span class="ax-transition h-ax-50 w-ax-300 rounded-sm bg-border group-hover/resize:bg-muted-foreground group-data-[dragging]/resize:bg-ring" />
          </ResizeHandle.resize_handle>
        </Collapsible.collapsible_content>
      </Collapsible.collapsible>
    </div>
    """
  end

  defp percent(%{done: done, total: total}) when total > 0 do
    round(done * 100 / total)
  end

  defp percent(_checklist), do: 0
end
