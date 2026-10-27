defmodule LagrangeWeb.Shell.Declarations do
  @moduledoc """
  What the registered pipelines declare for a person to read, in the
  reader's language (`studio/FR-404`): each gate's label, its description and the labels of
  its inputs, choices and actions, in the `declarations` gettext domain,
  and the engine's refusals of an answer, in the `errors` domain. The labels
  come from the product's pipelines, so the product's
  `DeclarationMessages` holds each as a literal
  `mix gettext.extract` finds; a label with no translation reads as declared.
  """
  use Gettext, backend: LagrangeWeb.Gettext

  alias Lagrange.Engine.Pipeline.Info
  alias Lagrange.Engine.Pipelines

  @refusals [
    {dgettext_noop("errors", "must be less than or equal to %{max}"), [:max]},
    {dgettext_noop("errors", "must be greater than or equal to %{min}"), [:min]},
    {dgettext_noop("errors", "must be less than %{less_than}"), [:less_than]},
    {dgettext_noop("errors", "must be greater than %{greater_than}"), [:greater_than]},
    {dgettext_noop("errors", "length must be less than or equal to %{max}"), [:max]},
    {dgettext_noop("errors", "length must be greater than or equal to %{min}"), [:min]},
    {dgettext_noop("errors", "has %{ids}, which is not among the options"), [:ids]},
    {dgettext_noop("errors", "must be an integer"), []},
    {dgettext_noop("errors", "must be a float"), []},
    {dgettext_noop("errors", "is required"), []},
    {dgettext_noop("errors", "is invalid"), []},
    {dgettext_noop("errors", "is not one of the options"), []},
    {dgettext_noop("errors", "takes one option"), []},
    {dgettext_noop("errors", "is not an answer this question takes"), []}
  ]

  @doc "Every label the registered pipelines' gates declare, each once."
  @spec labels() :: [String.t()]
  def labels do
    for module <- Pipelines.declarations(),
        gate <- Info.gates(module),
        gate.actions != [],
        label <-
          [gate.label, gate.description] ++
            Enum.map(gate.inputs ++ gate.choices, &(&1.label || words(&1.name))) ++
            Enum.map(gate.actions, &(&1.label || words(&1.name))),
        is_binary(label) and label != "",
        uniq: true,
        do: label
  end

  @doc "The engine's refusal templates, each with the bindings it fills."
  @spec refusals() :: [{String.t(), [atom()]}]
  def refusals, do: @refusals

  @doc "`label` in the current locale; a label with no translation as declared."
  @spec label(String.t() | nil) :: String.t() | nil
  def label(label) when is_binary(label),
    do: Gettext.dgettext(LagrangeWeb.Gettext, "declarations", label)

  def label(label), do: label

  @doc """
  An engine refusal (`Lagrange.Engine.Gate.InvalidAnswer`'s message, its
  template already filled) in the current locale; a message no template
  matches reads as given.
  """
  @spec refusal(String.t()) :: String.t()
  def refusal(message) when is_binary(message) do
    Enum.find_value(@refusals, message, fn {template, keys} ->
      case Regex.named_captures(pattern(template), message) do
        nil -> nil
        found -> Gettext.dgettext(LagrangeWeb.Gettext, "errors", template, bindings(found, keys))
      end
    end)
  end

  def refusal(message), do: message

  defp pattern(template) do
    template
    |> String.split(~r/%\{\w+\}/, include_captures: true)
    |> Enum.map_join(fn
      "%{" <> rest -> "(?<#{String.trim_trailing(rest, "}")}>.+)"
      text -> Regex.escape(text)
    end)
    |> then(&Regex.compile!("^" <> &1 <> "$"))
  end

  defp words(name), do: name |> to_string() |> String.replace("_", " ") |> String.capitalize()

  defp bindings(found, keys), do: for(key <- keys, do: {key, Map.fetch!(found, to_string(key))})
end
