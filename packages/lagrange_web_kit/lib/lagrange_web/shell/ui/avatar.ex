defmodule LagrangeWeb.Shell.UI.Avatar do
  @moduledoc "The \"Admin\" mark a curator's avatar carries."
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component
  use Gettext, backend: LagrangeWeb.Gettext

  @doc """
  The "Admin" text mark on a curator's avatar.

  Render it as a sibling of the avatar, never its child: the avatar clips its
  content to a circle. Place both inside a `relative` box; this hangs from
  that box's lower edge.
  """
  attr(:admin?, :boolean, required: true)
  attr(:class, :any, default: nil)
  attr(:rest, :global)

  def avatar_badge(assigns) do
    ~H"""
    <span
      :if={@admin?}
      data-part="avatar-admin-badge"
      class={
        classes([
          "pointer-events-none absolute -bottom-1.5 left-1/2 -translate-x-1/2 rounded-full",
          "bg-primary px-1 py-px text-[0.5625rem] font-semibold uppercase leading-none",
          "text-primary-foreground ring-1 ring-background",
          @class
        ])
      }
      {@rest}
    >
      {gettext("Admin")}
    </span>
    """
  end
end
