defmodule AxonnWeb.Shell.UI do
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
  `Helpers` are rendered by `AxonnWeb.Shell.CoreComponents` too.

  A new component is written here, on a native element where one exists:
  name it under `AxonnWeb.Shell.UI`, state its colours as token roles,
  and add it to the import list above.

  To change a component from the server, re-render it: its state is in its
  markup or in the browser's own element state.
  """
  @moduledoc tier: :extension

  def component do
    quote do
      use Phoenix.Component

      import AxonnWeb.Shell.UI.Helpers
      import AxonnWeb.Shell.CoreComponents, only: [icon: 1]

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
      import AxonnWeb.Shell.UI.ActionButton
      import AxonnWeb.Shell.UI.ActionGroup
      import AxonnWeb.Shell.UI.ActionMenu
      import AxonnWeb.Shell.UI.Alert
      import AxonnWeb.Shell.UI.Avatar
      import AxonnWeb.Shell.UI.Badge
      import AxonnWeb.Shell.UI.Button
      import AxonnWeb.Shell.UI.Card
      import AxonnWeb.Shell.UI.Checkbox
      import AxonnWeb.Shell.UI.Collapsible
      import AxonnWeb.Shell.UI.Dialog
      import AxonnWeb.Shell.UI.DropdownMenu
      import AxonnWeb.Shell.UI.Form
      import AxonnWeb.Shell.UI.GuidePanel
      import AxonnWeb.Shell.UI.Helpers
      import AxonnWeb.Shell.UI.IllustratedMessage
      import AxonnWeb.Shell.UI.InlineAlert
      import AxonnWeb.Shell.UI.Input
      import AxonnWeb.Shell.UI.Label
      import AxonnWeb.Shell.UI.Popover
      import AxonnWeb.Shell.UI.Progress
      import AxonnWeb.Shell.UI.ProgressCircle
      import AxonnWeb.Shell.UI.ScrollArea
      import AxonnWeb.Shell.UI.SegmentedControl
      import AxonnWeb.Shell.UI.Separator
      import AxonnWeb.Shell.UI.SideNav
      import AxonnWeb.Shell.UI.Skeleton
      import AxonnWeb.Shell.UI.Switch
      import AxonnWeb.Shell.UI.Tabs
      import AxonnWeb.Shell.UI.Textarea
      import AxonnWeb.Shell.UI.Toggle
      import AxonnWeb.Shell.UI.ToggleGroup
      import AxonnWeb.Shell.UI.Tooltip
      import AxonnWeb.Shell.CoreComponents, only: [icon: 1]
    end
  end
end
