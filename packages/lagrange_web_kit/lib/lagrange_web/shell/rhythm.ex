defmodule LagrangeWeb.Shell.Rhythm do
  @moduledoc """
  The rhythm rule: one gap and one inset per nesting context, for the whole
  Studio surface.

  Left to each file, spacing drifts into a long tail of one-off utilities and
  the surface loses its rhythm. A fixed table, small enough to pick from
  rather than measure, makes a spacing difference always a nesting difference.

  ## The table

  Every gap and every inset on the Studio surface is one of these.

  | Context | What it separates | Gap | Inset |
  |---|---|---|---|
  | `:page` | The shell header from the row beneath it, and the row's top-level regions from one another -- rail, conversation panel, workspace, contextual panel | `--spacing-ax-400` (24px) | `--spacing-ax-400` (24px) |
  | `:section` | Named blocks within one region: the rail's projects from its conversations, the preview panel's state block from its mechanism block | `--spacing-ax-300` (16px) | `--spacing-ax-300` (16px) |
  | `:group` | Sibling members of one repeated set: rail entries, transcript events, listed canvas items | `--spacing-ax-200` (12px) | `--spacing-ax-200` (12px) |
  | `:control` | A control's own parts: an icon from its label, a field from its inline error | `--spacing-ax-100` (8px) | `--spacing-ax-100` inline / `--spacing-ax-75` block |

  In Tailwind: `gap-ax-400`, `p-ax-300`, `px-ax-100 py-ax-75`, and so on. The
  bridge is in `assets/css/app.css`'s `@theme inline` block; the values come
  from `assets/css/tokens/theme.css`, the studio's one token source.

  `:control` is the only row whose inset differs by axis: a label runs
  horizontally, and a square inset makes buttons look wrong. Any other
  asymmetry has to argue for itself.

  The rule does not decide size (heights, widths, canvas item dimensions).
  `--spacing-ax-25` (1px) and `--spacing-ax-50` (2px) are hairlines: legal in
  the ramp, illegal as a gap.

  `contexts/0` is what the guard reads, so the table is written once.

  ⚠️ This is the stated rule the component files are tested against, written
  independently of them; never derive it from what they currently do.
  """
  @moduledoc tier: :internal

  @typedoc "A nesting context on the Studio surface."
  @type context :: :page | :section | :group | :control

  @table %{
    page: %{gap: "400", inset_inline: "400", inset_block: "400"},
    section: %{gap: "300", inset_inline: "300", inset_block: "300"},
    group: %{gap: "200", inset_inline: "200", inset_block: "200"},
    control: %{gap: "100", inset_inline: "100", inset_block: "75"}
  }

  # The ramp steps that may carry a gap. `25` and `50` are hairlines and `600`
  # upward is page furniture, neither of which is rhythm.
  @gap_steps @table |> Map.values() |> Enum.map(& &1.gap) |> Enum.uniq() |> Enum.sort()

  @doc """
  The rhythm table, keyed by context.

  Values are bare ramp steps (`"400"`), not utilities, so a caller that needs
  `gap-ax-400`, `p-ax-400` or `var(--ax-space-400)` builds the one it wants
  without this module having to know which.
  """
  @spec contexts() :: %{
          context() => %{gap: String.t(), inset_inline: String.t(), inset_block: String.t()}
        }
  def contexts, do: @table

  @doc "The ramp steps this rule permits as a gap, ascending."
  @spec gap_steps() :: [String.t()]
  def gap_steps, do: @gap_steps

  @doc """
  The Tailwind gap utility for a context.

      iex> LagrangeWeb.Shell.Rhythm.gap(:section)
      "gap-ax-300"
  """
  @spec gap(context()) :: String.t()
  def gap(context) when is_map_key(@table, context), do: "gap-ax-" <> @table[context].gap

  @doc """
  The Tailwind inset utilities for a context, as one class string.

  `:control` returns two utilities because its inset is asymmetric by axis;
  every other context returns one, since `p-ax-N` is shorter than
  `px-ax-N py-ax-N` and says the same thing.

      iex> LagrangeWeb.Shell.Rhythm.inset(:group)
      "p-ax-200"

      iex> LagrangeWeb.Shell.Rhythm.inset(:control)
      "px-ax-100 py-ax-75"
  """
  @spec inset(context()) :: String.t()
  def inset(context) when is_map_key(@table, context) do
    %{inset_inline: inline, inset_block: block} = @table[context]

    if inline == block, do: "p-ax-" <> inline, else: "px-ax-#{inline} py-ax-#{block}"
  end
end
