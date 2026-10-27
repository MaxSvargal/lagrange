defmodule LagrangeWeb.Shell.Tiers do
  @moduledoc """
  The width vocabulary for the Studio surface: two tiers, both derived, and the
  only place a responsive prefix is written. The surface is mobile-first by
  decision, and a width rule with one owner cannot grow a second definition.
  That ownership is a convention: write no breakpoint utility elsewhere.

  ## The two tiers, and where each number comes from

  | Tier | Min width | Tailwind | What changes at it |
  |---|---|---|---|
  | `:columns` | **768px** | `md:` | The side regions stop being overlays and become columns beside the workspace |
  | `:inspector` | **1024px** | `lg:` | The contextual panel becomes a third column instead of an overlay |

  `:columns` is read, not chosen: `assets/css/tokens/theme.css` declares
  `@media (width < 768px)` as the density breakpoint, and a layout tier at a
  different width would change type and shape at two unrelated widths.

  `:inspector` is `:columns` plus one region column (`region_column/0`, 256px,
  the rail's `w-64`): the contextual panel earns a column when there is room
  for one more. Landing on Tailwind's `md`/`lg` is a convenience; if the
  density breakpoint moved, these would become arbitrary-value variants.

  ## Why the utilities are literals

  Tailwind generates a class only if it sees the finished string in a scanned
  file; `"md:" <> utility` built at runtime renders with no rule behind it and
  no warning. So `@utilities` holds finished strings, and `at/2` raises on an
  unknown pair.
  """

  @typedoc "A width tier on the Studio surface."
  @type tier :: :columns | :inspector

  # The width every side region already is (`w-64`): the rail, the conversation
  # panel. `:inspector` is derived from it, so it is stated once here.
  @region_column 256

  # The narrow end of `checked_widths/0`. A common phone's CSS width, and the
  # only one of the three that is not already a tier boundary.
  @phone_width 375

  @tiers %{
    columns: %{min_width: 768, prefix: "md"},
    inspector: %{min_width: 1024, prefix: "lg"}
  }

  # Finished strings, for the reason in the moduledoc. Grouped by tier, keyed by
  # the base utility so a caller writes what it means and gets back what
  # Tailwind has actually generated.
  @utilities %{
    columns: %{
      "block" => "md:block",
      "hidden" => "md:hidden",
      "data-[state=expanded]:flex" => "md:data-[state=expanded]:flex",
      "data-[rail=closed]:visible" => "md:data-[rail=closed]:visible",
      "data-[conversations=closed]:block" => "md:data-[conversations=closed]:block",
      "shadow-none" => "md:shadow-none",
      "shadow-ground" => "md:shadow-ground",
      "z-auto" => "md:z-auto",
      "inline" => "md:inline",
      "inline-flex" => "md:inline-flex",
      "contents" => "md:contents",
      "flex" => "md:flex",
      "flex-row" => "md:flex-row",
      "flex-nowrap" => "md:flex-nowrap",
      "static" => "md:static",
      "relative" => "md:relative",
      "inset-auto" => "md:inset-auto",
      "w-64" => "md:w-64",
      # The rail's resting width as a COLUMN, and the
      # only utility on this surface whose value a reader can change. It is a
      # named utility rather than `w-[var(--ax-rail-w)]` because the clamp has
      # to live somewhere: `app.css` gives it `max(min, min(chosen, max))`, so
      # a value the drag handle writes out of range is bounded by the rule
      # rather than by the handle remembering to bound it.
      "ax-rail-width" => "md:ax-rail-width",

      # The rail's way back, laid out only while the
      # column it restores is collapsed. It is a `peer-` rule because the
      # trigger is a SIBLING of the `<aside>`: the collapse control itself now
      # lives inside the heading, where `studio/FR-036/S4` puts it, and a
      # control that hides itself with the region it hides needs a counterpart
      # that does not.
      "peer-data-[state=collapsed]:inline-flex" => "md:peer-data-[state=collapsed]:inline-flex",

      # The rail's resize handle, reachable only while
      # the column it resizes is there to resize. Same `peer-` shape and same
      # reason as the trigger above -- the handle is a SIBLING of the
      # `<aside>`, because a handle inside the region would have to be
      # positioned against an edge whose place is what it is dragging. It stays
      # laid out while collapsed (only invisible), so the row does not step
      # while the column eases shut.
      "peer-data-[state=collapsed]:invisible" => "md:peer-data-[state=collapsed]:invisible",
      # The collapsed column stays laid out and eases its width, and the
      # trigger lies over the strip it leaves instead of taking a place in the
      # row.
      "data-[state=collapsed]:flex" => "md:data-[state=collapsed]:flex",
      "data-[state=collapsed]:-translate-x-full" => "md:data-[state=collapsed]:-translate-x-full",
      "absolute" => "md:absolute",
      "top-0" => "md:top-0",
      "left-0" => "md:left-0",
      "z-30" => "md:z-30",
      "w-auto" => "md:w-auto",
      "max-w-md" => "md:max-w-md",
      "max-w-none" => "md:max-w-none",
      "translate-x-0" => "md:translate-x-0",
      "border-r" => "md:border-r",
      "border-l" => "md:border-l",
      "bg-transparent" => "md:bg-transparent",
      "border-0" => "md:border-0",
      "rounded-none" => "md:rounded-none",
      "overflow-visible" => "md:overflow-visible",
      "p-0" => "md:p-0",
      "p-ax-400" => "md:p-ax-400",
      "gap-ax-400" => "md:gap-ax-400"
    },
    inspector: %{
      "block" => "lg:block",
      "hidden" => "lg:hidden",
      "data-[conversations=closed]:block" => "lg:data-[conversations=closed]:block",
      "inline" => "lg:inline",
      "contents" => "lg:contents",
      "flex" => "lg:flex",
      "static" => "lg:static",
      "relative" => "lg:relative",
      "inset-auto" => "lg:inset-auto",
      "z-auto" => "lg:z-auto",
      "w-80" => "lg:w-80",
      # As `ax-rail-width` above, for the inspection panel.
      "ax-inspector-width" => "lg:ax-inspector-width",
      "w-auto" => "lg:w-auto",
      "max-w-none" => "lg:max-w-none",
      "translate-x-0" => "lg:translate-x-0",
      "border-l" => "lg:border-l",
      "border-0" => "lg:border-0",
      "rounded-none" => "lg:rounded-none",
      "overflow-visible" => "lg:overflow-visible",
      "shadow-none" => "lg:shadow-none",
      "bg-transparent" => "lg:bg-transparent",
      "p-0" => "lg:p-0",
      "p-ax-200" => "lg:p-ax-200"
    }
  }

  @doc "Every tier, keyed by name."
  @spec tiers() :: %{tier() => %{min_width: pos_integer(), prefix: String.t()}}
  def tiers, do: @tiers

  @doc "The width in CSS pixels at or above which a tier applies."
  @spec min_width(tier()) :: pos_integer()
  def min_width(tier) when is_map_key(@tiers, tier), do: @tiers[tier].min_width

  @doc """
  The width of one side region, in CSS pixels.

  `:inspector`'s min width is `:columns`' plus this. Stated as a function so the
  derivation is checkable rather than a comment beside a literal.
  """
  @spec region_column() :: pos_integer()
  def region_column, do: @region_column

  @doc """
  The finished Tailwind class that applies `utility` at and above `tier`.

      iex> LagrangeWeb.Shell.Tiers.at(:columns, "flex-row")
      "md:flex-row"

      iex> LagrangeWeb.Shell.Tiers.at(:columns, ["static", "w-64"])
      "md:static md:w-64"

  Raises on a utility this module has not declared. That is deliberate: a class
  built by concatenation compiles and renders and has no CSS rule behind it,
  because `app.css` scans source files for finished strings. Adding a utility
  here is the step that makes it exist.
  """
  @spec at(tier(), String.t() | [String.t()]) :: String.t()
  def at(tier, utilities) when is_map_key(@utilities, tier) and is_list(utilities) do
    Enum.map_join(utilities, " ", &at(tier, &1))
  end

  def at(tier, utility) when is_map_key(@utilities, tier) do
    case Map.fetch(@utilities[tier], utility) do
      {:ok, class} ->
        class

      :error ->
        raise ArgumentError, """
        #{inspect(utility)} is not declared for the #{inspect(tier)} tier.

        Add it to `@utilities` in #{inspect(__MODULE__)}. It cannot be built by
        concatenation: Tailwind generates a class only when it can see the
        finished string in a scanned file, so a concatenated one renders with no
        rule behind it and nothing warns.

        Declared for #{inspect(tier)}: #{@utilities[tier] |> Map.keys() |> Enum.sort() |> Enum.join(", ")}
        """
    end
  end

  @doc """
  The widths, in CSS pixels, at which a layout change is shown before it is
  committed (`016-FR-062a`).

  ⚠️ **Derived, not chosen.** The narrow end is a phone -- the one width this
  module's tiers say nothing about, because below `:columns` there are no tier
  utilities at all and a layout that breaks there breaks silently. The other two
  are `min_width(:columns)` and `min_width(:inspector)` exactly: the widths at
  which this surface's own arrangement changes are the widths at which a
  builder's layout is most likely to. Stating them as literals here would let the
  preview drift from the breakpoints the rest of the surface is built on.
  """
  @spec checked_widths() :: [pos_integer()]
  def checked_widths, do: [@phone_width, min_width(:columns), min_width(:inspector)]

  @doc "Every finished class this module can produce, for the vocabulary guard."
  @spec declared() :: [String.t()]
  def declared do
    @utilities |> Map.values() |> Enum.flat_map(&Map.values/1) |> Enum.sort()
  end
end
