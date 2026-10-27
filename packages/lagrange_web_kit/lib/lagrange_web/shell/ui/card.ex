defmodule LagrangeWeb.Shell.UI.Card do
  @moduledoc """
  Card components: a raised container with header, content and footer parts.
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component

  @doc """
  Renders a card container.

  ## Examples:

      <.card>
        <.card_header>
          <.card_title>Account Settings</.card_title>
          <.card_description>Manage your account settings.</.card_description>
        </.card_header>
        <.card_content>
          <p>Your account details and preferences.</p>
        </.card_content>
        <.card_footer>
          <.button variant="outline">Cancel</.button>
          <.button>Save</.button>
        </.card_footer>
      </.card>
  """

  attr :class, :any, default: nil

  # The caller picks the element (an `<article>`, say), so gaining the card's
  # styling never costs a landmark.
  attr :as, :string, default: "div"

  slot :inner_block, required: true
  attr :rest, :global

  def card(assigns) do
    ~H"""
    <.dynamic
      tag={@as}
      class={
        classes([
          # An elevation role (`shadow-raised`), never a `shadow-<size>`.
          "rounded-xl bg-card text-card-foreground shadow-raised",
          @class
        ])
      }
      {@rest}
    >
      {render_slot(@inner_block)}
    </.dynamic>
    """
  end

  @doc """
  Renders a card header section for title and description.
  """
  attr :class, :string, default: nil
  slot :inner_block, required: true
  attr :rest, :global

  def card_header(assigns) do
    ~H"""
    <div class={classes(["flex flex-col space-y-1.5 p-6", @class])} {@rest}>
      {render_slot(@inner_block)}
    </div>
    """
  end

  @doc """
  Renders a card title within the header section.
  """
  attr :class, :string, default: nil
  slot :inner_block, required: true
  attr :rest, :global

  def card_title(assigns) do
    ~H"""
    <h3 class={classes(["text-2xl font-bold leading-none tracking-tight", @class])} {@rest}>
      {render_slot(@inner_block)}
    </h3>
    """
  end

  @doc """
  Renders a card description within the header section.
  """
  attr :class, :string, default: nil
  slot :inner_block, required: true
  attr :rest, :global

  def card_description(assigns) do
    ~H"""
    <p class={classes(["text-sm text-muted-foreground", @class])} {@rest}>
      {render_slot(@inner_block)}
    </p>
    """
  end

  @doc """
  Renders the main content area of the card.
  """
  attr :class, :string, default: nil
  slot :inner_block, required: true
  attr :rest, :global

  def card_content(assigns) do
    ~H"""
    <div class={classes(["p-6 pt-0", @class])} {@rest}>
      {render_slot(@inner_block)}
    </div>
    """
  end

  @doc """
  Renders a footer section for the card, typically containing actions.
  """
  attr :class, :string, default: nil
  slot :inner_block, required: true
  attr :rest, :global

  def card_footer(assigns) do
    ~H"""
    <div class={classes(["flex items-center justify-between p-6 pt-0 ", @class])} {@rest}>
      {render_slot(@inner_block)}
    </div>
    """
  end
end
