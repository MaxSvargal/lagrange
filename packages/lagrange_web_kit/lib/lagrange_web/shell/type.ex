defmodule LagrangeWeb.Shell.Type do
  @moduledoc """
  The type hierarchy, and every piece of text on the Studio surface is one of
  its steps. The steps follow the reference's type styles, measured from its
  pages: chrome is 14px on 21px at weight 400, names and labels are 14px at
  450, titles are 450, metadata is 12px at 400, and nothing in the chrome is
  heavier than 480.

  | Step | The job | Utilities | Reference style |
  |---|---|---|---|
  | `:display` | the arrangement's whole subject, said once | `text-5xl` | none; the landing greeting |
  | `:heading` | the surface introducing itself | `text-xl font-medium` | title-xl, 20/25 at 450 |
  | `:title` | the name of a region inside the surface | `text-base font-medium` | title-base, 16/22.4 at 450 |
  | `:label` | a named block, or a control's own label | `text-label font-medium` | title-sm, 14/19.6 at 450 |
  | `:body` | text inside the interface | `text-sm` | control-sm and body-sm, 14/21 at 400 |
  | `:prose` | text meant to be read as language | `text-body-sm` | body-sm, 14/21 at 400 |
  | `:detail` | metadata beside something else | `text-xs` | 12/16 at 400 |
  | `:annotation` | metadata inside something being read | `text-xs` | 12/16 at 400 |
  | `:code` | source, shown as source | `text-sm font-mono` | 14/21 mono |

  `:detail` and `:annotation` draw the same but have different jobs. A step
  pins size and weight, never colour, which the surface chooses.
  `font-semibold` compiles to nothing. `mix design.lint` reads `steps/0`.
  """

  @typedoc "A rank in the Studio type hierarchy."
  @type step ::
          :display
          | :heading
          | :title
          | :label
          | :body
          | :prose
          | :detail
          | :annotation
          | :code

  @table %{
    display: %{size: "text-5xl", weight: nil, treatment: nil},
    heading: %{size: "text-xl", weight: "font-medium", treatment: nil},
    title: %{size: "text-base", weight: "font-medium", treatment: nil},
    label: %{size: "text-label", weight: "font-medium", treatment: nil},
    body: %{size: "text-sm", weight: nil, treatment: nil},
    prose: %{size: "text-body-sm", weight: nil, treatment: nil},
    detail: %{size: "text-xs", weight: nil, treatment: nil},
    annotation: %{size: "text-xs", weight: nil, treatment: nil},
    code: %{size: "text-sm", weight: nil, treatment: "font-mono"}
  }

  @sizes @table |> Map.values() |> Enum.map(& &1.size) |> Enum.uniq() |> Enum.sort()

  @doc """
  The type table, keyed by step. Values are the utilities themselves, not ramp
  names.
  """
  @spec steps() :: %{
          step() => %{
            size: String.t(),
            weight: String.t() | nil,
            treatment: String.t() | nil
          }
        }
  def steps, do: @table

  @doc "The size utilities this table permits, ascending by ramp position."
  @spec sizes() :: [String.t()]
  def sizes, do: @sizes

  @doc """
  The utilities for a step, as one class string.

      iex> LagrangeWeb.Shell.Type.at(:body)
      "text-sm"

      iex> LagrangeWeb.Shell.Type.at(:title)
      "text-base font-medium"

      iex> LagrangeWeb.Shell.Type.at(:detail)
      "text-xs"

      iex> LagrangeWeb.Shell.Type.at(:code)
      "text-sm font-mono"
  """
  @spec at(step()) :: String.t()
  def at(step) when is_map_key(@table, step) do
    %{size: size, weight: weight, treatment: treatment} = @table[step]

    [size, weight, treatment]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(" ")
  end
end
