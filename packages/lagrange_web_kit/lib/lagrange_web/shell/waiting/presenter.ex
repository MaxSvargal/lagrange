defmodule LagrangeWeb.Shell.Waiting.Presenter do
  @moduledoc """
  Pure mapping behind `LagrangeWeb.Shell.Waiting`: the lines a role
  offered, reduced to the ones there is anything to say, and a build's progress
  in words.
  """
  @moduledoc tier: :internal

  use Gettext, backend: LagrangeWeb.Gettext

  @doc """
  The sentences worth showing. `nil`, an empty list and a list of blanks all
  map to `[]`: a role writes this array itself, so "no lines" comes in several
  shapes.
  """
  @spec sentences(term()) :: [String.t()]
  def sentences(lines) when is_list(lines) do
    lines
    |> Enum.filter(&is_binary/1)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
  end

  def sentences(_none), do: []

  @doc "What a build's progress says in words (`studio/FR-394`)."
  @spec build_label(map()) :: String.t()
  def build_label(%{phase: :deps, done: done, total: total}) when is_integer(total),
    do: dgettext("studio", "Building dependencies, %{done} of %{total}", done: done, total: total)

  def build_label(%{phase: :deps}), do: dgettext("studio", "Building dependencies")

  def build_label(%{phase: :app, files: files}) when is_integer(files),
    do:
      dngettext(
        "studio",
        "Compiling the app, %{count} file",
        "Compiling the app, %{count} files",
        files
      )

  def build_label(%{phase: :app}), do: dgettext("studio", "Compiling the app")
  def build_label(%{phase: :starting}), do: dgettext("studio", "Starting the app")

  @doc "The bar's value out of 100, or `nil` when the total is unknown."
  @spec build_percent(map()) :: 0..100 | nil
  def build_percent(%{fraction: fraction}) when is_number(fraction), do: round(fraction * 100)
  def build_percent(_unknown), do: nil
end
