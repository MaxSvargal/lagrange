defmodule LagrangeWeb.Shell.Guide do
  @moduledoc """
  The guide's frame: a panel over the canvas for one guide,
  and the live region that announces the open guide's title. What each panel
  says is the product's.
  """
  @moduledoc tier: :public
  use Phoenix.Component

  alias LagrangeWeb.Shell.UI.GuidePanel

  @doc "The id of the panel of `kind`."
  @spec id(atom()) :: String.t()
  def id(kind), do: "studio-guide-#{kind}"

  attr :guide, :map,
    required: true,
    doc: "The open guide: `kind`, `opened_by`, `key` and `ticked?`."

  attr :title, :string, required: true
  attr :placement, :string, default: nil, doc: "Where over the canvas the panel sits."
  attr :mutable, :boolean, default: true, doc: "Whether the panel offers \"Don't show again\"."
  slot :illustration
  slot :inner_block, required: true
  slot :actions
  slot :mute_note, doc: "What \"Don't show again\" hides and where it comes back."

  @doc "The panel of `guide`'s kind, over the canvas."
  def panel(assigns) do
    ~H"""
    <GuidePanel.guide_panel
      id={id(@guide.kind)}
      kind={to_string(@guide.kind)}
      title={@title}
      placement={@placement}
      opened-by={to_string(@guide.opened_by)}
      guide-key={@guide.key}
      data-step={step(Map.get(@guide, :step))}
      region="studio-canvas"
      muted={@guide.ticked?}
      mutable={@mutable}
      on-close="guide_close"
      on-mute="guide_tick"
    >
      <:illustration :if={@illustration != []}>{render_slot(@illustration)}</:illustration>
      {render_slot(@inner_block)}
      <:actions :if={@actions != []}>{render_slot(@actions)}</:actions>
      <:mute_note :if={@mute_note != []}>{render_slot(@mute_note)}</:mute_note>
    </GuidePanel.guide_panel>
    """
  end

  defp step({step, _intent}), do: step
  defp step(step), do: step

  attr :title, :string, default: nil, doc: "The open guide's title, or `nil` with none open."
  attr :reported?, :boolean, default: false, doc: "Whether the browser said what it closed."
  slot :inner_block, doc: "The panels drawn for the open guide."

  @doc "The live region that announces the open guide, and its panels."
  def host(assigns) do
    ~H"""
    <div id="studio-guide" data-reported={@reported?} aria-live="polite" class="sr-only">
      {@title}
    </div>
    {render_slot(@inner_block)}
    """
  end
end
