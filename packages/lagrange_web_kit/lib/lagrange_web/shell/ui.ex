defmodule LagrangeWeb.Shell.UI do
  @moduledoc """
  # Precedence. Read this before styling a screen.

  The UI kit, derived from `salad_ui` 1.0.0 (MIT `ui/LICENSE`)
  and now this project's own: native elements plus the delegated listeners
  in `assets/js/ui/`. The upstream package is not a dependency.

  ## Two layers, and which one wins

  | Governed by the **token system** (`assets/css/tokens/theme.css`) | Governed by **these components** |
  |---|---|
  | colour and contrast | arrangement and composition |
  | focus treatment | density and rhythm |
  | corner radius and elevation | choreography — what moves, in what order |
  | type scale | which element is used for what |
  | motion *duration* | motion *presence* |

  When the two disagree, the token system wins: the value space is closed,
  and a component that names its own colour reopens it. A component names a
  role and never a value:

      <div class="bg-muted text-muted-foreground border-border">   # yes
      <div class="bg-gray-100 text-gray-600 border-gray-300">      # no
      <div class="bg-[#e9e9e9]">                                   # no

  The role names are shadcn's, given values in exactly one place: the
  `@theme inline` bridge at the top of `assets/css/app.css`, every one an
  `--ax-*` role.

  Spacing is not bridged: Tailwind's `p-4`/`gap-2` are a linear `--spacing`
  multiplier and `--ax-space-*` is a non-linear ramp, so spacing
  utilities stay Tailwind's and `--ax-space-*` applies only to hand-written rules.

  ## Changing one of these files

  Keep the role vocabulary, and remember the field and button classes in
  `Helpers` are rendered by `LagrangeWeb.Shell.CoreComponents` too.

  A new component is written here, on a native element where one exists:
  name it under `LagrangeWeb.Shell.UI`, state its colours as token roles,
  and add it to the import list above.

  To change a component from the server, re-render it: its state is in its
  markup or in the browser's own element state.
  """
  @moduledoc tier: :extension

  def component do
    quote do
      use Phoenix.Component

      import LagrangeWeb.Shell.UI.Helpers
      import LagrangeWeb.Shell.CoreComponents, only: [icon: 1]

      alias Phoenix.LiveView.JS

      defp classes(input) do
        TwMerge.merge(List.flatten(input))
      end
    end
  end

  @doc """
  When used, dispatch to the appropriate macro.
  """
  defmacro __using__(which) when is_atom(which) do
    apply(__MODULE__, which, [])
  end

  defmacro __using__(_) do
    quote do
      import LagrangeWeb.Shell.UI.ActionButton
      import LagrangeWeb.Shell.UI.ActionGroup
      import LagrangeWeb.Shell.UI.ActionMenu
      import LagrangeWeb.Shell.UI.Alert
      import LagrangeWeb.Shell.UI.Avatar
      import LagrangeWeb.Shell.UI.Badge
      import LagrangeWeb.Shell.UI.Button
      import LagrangeWeb.Shell.UI.Card
      import LagrangeWeb.Shell.UI.Checkbox
      import LagrangeWeb.Shell.UI.Collapsible
      import LagrangeWeb.Shell.UI.Dialog
      import LagrangeWeb.Shell.UI.DropdownMenu
      import LagrangeWeb.Shell.UI.Form
      import LagrangeWeb.Shell.UI.GuidePanel
      import LagrangeWeb.Shell.UI.Helpers
      import LagrangeWeb.Shell.UI.IllustratedMessage
      import LagrangeWeb.Shell.UI.InlineAlert
      import LagrangeWeb.Shell.UI.Input
      import LagrangeWeb.Shell.UI.Label
      import LagrangeWeb.Shell.UI.Popover
      import LagrangeWeb.Shell.UI.Progress
      import LagrangeWeb.Shell.UI.ProgressCircle
      import LagrangeWeb.Shell.UI.ScrollArea
      import LagrangeWeb.Shell.UI.SegmentedControl
      import LagrangeWeb.Shell.UI.Separator
      import LagrangeWeb.Shell.UI.SideNav
      import LagrangeWeb.Shell.UI.Skeleton
      import LagrangeWeb.Shell.UI.Switch
      import LagrangeWeb.Shell.UI.Tabs
      import LagrangeWeb.Shell.UI.Textarea
      import LagrangeWeb.Shell.UI.Toggle
      import LagrangeWeb.Shell.UI.ToggleGroup
      import LagrangeWeb.Shell.UI.Tooltip
      import LagrangeWeb.Shell.CoreComponents, only: [icon: 1]
    end
  end
end
