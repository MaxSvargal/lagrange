defmodule LagrangeWeb.Shell.UI.Avatar do
  @moduledoc """
  Avatar for user profile pictures: a container, an image, and a fallback
  (initials or an icon) shown while the image loads or when it fails.

  ## Examples:

      <.avatar>
        <.avatar_image src="/images/profile.jpg" alt="User avatar" />
        <.avatar_fallback>JD</.avatar_fallback>
      </.avatar>

      <.avatar class="h-12 w-12">
        <.avatar_image src={@user.avatar_url} alt={@user.name} />
        <.avatar_fallback>
          <.icon name="lucide-user" class="size-6" />
        </.avatar_fallback>
      </.avatar>
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component
  use Gettext, backend: LagrangeWeb.Gettext

  @doc """
  Renders an avatar container.

  The avatar container is a wrapper that holds the avatar image and fallback content.

  ## Options

  * `:class` - Additional CSS classes to apply to the avatar container.

  The container needs `inline-flex`: as a plain inline box, `h-10 w-10` do
  not apply and the fallback's `h-full` resolves to `auto`.

  ## Examples

      <.avatar>
        <.avatar_image src="/images/profile.jpg" alt="User avatar" />
        <.avatar_fallback>JD</.avatar_fallback>
      </.avatar>

      <.avatar class="h-16 w-16">...</.avatar>
  """
  attr(:class, :any, default: nil)
  attr(:rest, :global)
  slot(:inner_block, required: false)

  def avatar(assigns) do
    ~H"""
    <span
      class={
        classes(["relative inline-flex h-10 w-10 shrink-0 overflow-hidden rounded-full", @class])
      }
      {@rest}
    >
      {render_slot(@inner_block)}
    </span>
    """
  end

  @doc """
  Renders an avatar image.

  The image is set to display only after it has loaded, preventing layout shifts
  and allowing the fallback to show during loading.

  ## Options

  * `:src` - The URL of the avatar image.
  * `:alt` - The alt text for the image for accessibility.
  * `:class` - Additional CSS classes to apply to the image.

  ## Examples

      <.avatar_image src="/images/profile.jpg" alt="User profile" />
      <.avatar_image src={@user.avatar_url} alt={@user.name} class="border-2" />
  """
  attr(:class, :string, default: nil)
  attr(:rest, :global, include: ~w(alt src))

  def avatar_image(assigns) do
    ~H"""
    <img
      class={classes(["aspect-square h-full w-full", @class])}
      {@rest}
      phx-update="ignore"
      style="display:none"
      onload="this.style.display=''"
    />
    """
  end

  @doc """
  Renders an avatar fallback element.

  The fallback is displayed when the avatar image is not available or during image loading.
  This can contain text (like user initials) or an icon.

  ## Options

  * `:class` - Additional CSS classes to apply to the fallback element.

  ## Examples

      <.avatar_fallback>JD</.avatar_fallback>

      <.avatar_fallback class="bg-primary text-primary-foreground">
        <.icon name="lucide-user" class="size-5" />
      </.avatar_fallback>
  """
  attr(:class, :any, default: nil)
  attr(:rest, :global)
  slot(:inner_block, required: false)

  def avatar_fallback(assigns) do
    ~H"""
    <span
      class={
        classes(["flex h-full w-full items-center justify-center rounded-full bg-muted", @class])
      }
      {@rest}
    >
      {render_slot(@inner_block)}
    </span>
    """
  end

  @doc """
  The "Admin" text mark on a curator's avatar.

  Render it as a sibling of `avatar/1`, never its child: the avatar clips its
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
