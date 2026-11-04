defmodule LagrangeAdminWeb.Swimlanes do
  @moduledoc "A run's timeline as SVG swimlanes (`admin-console/FR-028`, `FR-060`)."
  @moduledoc tier: :public
  use LagrangeAdminWeb, :html

  @typedoc "Offsets are seconds from the run's first moment."
  @type lane :: %{
          id: String.t(),
          kind: :stage | :design_lane,
          label: String.t(),
          from: non_neg_integer(),
          to: non_neg_integer(),
          walls: [%{code: String.t(), at: non_neg_integer()}],
          stage_id: String.t() | nil
        }

  @type pause :: %{
          id: String.t(),
          kind: atom(),
          waited_on: String.t(),
          from: non_neg_integer(),
          to: non_neg_integer(),
          seconds: non_neg_integer(),
          open?: boolean()
        }

  @type timeline :: %{
          optional(:start) => DateTime.t() | nil,
          span: non_neg_integer(),
          lanes: [lane()],
          pauses: [pause()]
        }

  @label 190
  @plot 780
  @row 26

  attr :timeline, :map, required: true
  attr :run_id, :string, required: true

  @doc "One row per lane, a row of decision pauses, wall marks on their lane."
  def swimlanes(assigns) do
    rows = length(assigns.timeline.lanes) + 1

    assigns =
      assign(assigns,
        height: rows * @row + 20,
        label: @label,
        row: @row,
        pause_y: length(assigns.timeline.lanes) * @row
      )

    ~H"""
    <.card id="run-timeline" title="Timeline" body_class="space-y-2">
      <p class="text-sm text-base-content/70">
        Each stage attempt and design lane by time; hatched bars are waits on a decision,
        red marks are walls. Select a lane for its manifest, or its context view.
      </p>
      <svg
        viewBox={"0 0 #{@label + 790} #{@height}"}
        class="w-full"
        role="img"
        aria-label="Run timeline"
      >
        <defs>
          <pattern
            id="pause-hatch"
            width="6"
            height="6"
            patternUnits="userSpaceOnUse"
            patternTransform="rotate(45)"
          >
            <rect width="6" height="6" class="fill-base-200" />
            <line x1="0" y1="0" x2="0" y2="6" class="stroke-warning" stroke-width="3" />
          </pattern>
        </defs>
        <g
          :for={{lane, index} <- Enum.with_index(@timeline.lanes)}
          data-lane={lane.id}
          data-kind={lane.kind}
        >
          <text x="0" y={index * @row + 17} class="fill-base-content text-xs">{lane.label}</text>
          <a href={href(lane, @run_id)} data-manifest-link>
            <rect
              x={x(lane.from, @timeline.span)}
              y={index * @row + 5}
              width={width(lane.from, lane.to, @timeline.span)}
              height={@row - 10}
              rx="3"
              class={if lane.kind == :stage, do: "fill-primary", else: "fill-secondary"}
            >
              <title>{lane.label}: {duration(lane.to - lane.from)}</title>
            </rect>
          </a>
          <a
            :if={lane.stage_id}
            href={"/runs/#{@run_id}/stages/#{lane.stage_id}/context"}
            data-context-link
          >
            <text
              x={x(lane.to, @timeline.span) + 4}
              y={index * @row + 17}
              class="fill-base-content/60 text-xs"
            >
              context
            </text>
          </a>
          <g :for={wall <- lane.walls} data-wall={wall.code}>
            <path
              d={"M #{x(wall.at, @timeline.span)} #{index * @row + 2} l 5 0 l -5 9 l -5 -9 z"}
              class="fill-error"
            />
            <title>wall: {wall.code}</title>
          </g>
        </g>
        <g data-pauses>
          <text x="0" y={@pause_y + 17} class="fill-base-content text-xs">decisions</text>
          <g :for={pause <- @timeline.pauses} data-pause={pause.kind} data-seconds={pause.seconds}>
            <rect
              x={x(pause.from, @timeline.span)}
              y={@pause_y + 5}
              width={width(pause.from, pause.to, @timeline.span)}
              height={@row - 10}
              fill="url(#pause-hatch)"
            >
              <title>{pause.waited_on}: {duration(pause.seconds)}</title>
            </rect>
            <text
              x={x(pause.to, @timeline.span) + 4}
              y={@pause_y + 17}
              class="fill-base-content text-xs"
            >
              {duration(pause.seconds)}{if pause.open?, do: " so far"}
            </text>
          </g>
        </g>
      </svg>
    </.card>
    """
  end

  defp href(%{stage_id: nil}, _run_id), do: "#design-phase"
  defp href(%{stage_id: id}, _run_id), do: "#stage-#{id}"

  defp x(offset, span), do: @label + Float.round(offset / span * @plot, 1)

  defp width(from, to, span), do: max(Float.round((to - from) / span * @plot, 1), 2)

  @doc "Seconds as the timeline says them."
  @spec duration(non_neg_integer()) :: String.t()
  def duration(seconds) when seconds < 60, do: "#{seconds} s"
  def duration(seconds) when seconds < 3600, do: "#{div(seconds, 60)} min"
  def duration(seconds), do: "#{div(seconds, 3600)} h #{rem(div(seconds, 60), 60)} min"
end
