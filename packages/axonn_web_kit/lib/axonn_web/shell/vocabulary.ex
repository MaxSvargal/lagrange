defmodule AxonnWeb.Shell.Vocabulary do
  @moduledoc """
  The engine's words in the reader's language: `Axonn.Engine.Role`,
  `Axonn.Engine.TerminalCause` and `Axonn.Engine.GateKind` carry an English
  label per value, which is the msgid in the `vocabulary` domain. The values
  come from the product's pipelines, so the product's
  `AxonnWeb.VocabularyMessages` holds each label as a literal
  `mix gettext.extract` finds.
  """
  use Gettext, backend: AxonnWeb.Gettext

  alias Axonn.Engine.GateKind
  alias Axonn.Engine.Role
  alias Axonn.Engine.TerminalCause

  @vocabularies [Role, TerminalCause, GateKind]

  @doc "The word a person reads for `value` of `vocabulary`, in the current locale."
  @spec label(module(), atom() | String.t()) :: String.t()
  def label(vocabulary, value)

  def label(vocabulary, value) when vocabulary in @vocabularies and is_atom(value),
    do: Gettext.dgettext(AxonnWeb.Gettext, "vocabulary", vocabulary.label(value))

  def label(vocabulary, value) when vocabulary in @vocabularies and is_binary(value) do
    {:ok, value} = vocabulary.match(value)
    label(vocabulary, value)
  end

  @doc """
  A run's ending as a clause inside a sentence: the cause's word, lowercased,
  or the words for no recorded cause. The translated counterpart of
  `Axonn.Engine.TerminalCause.phrase/1`.
  """
  @spec phrase(term()) :: String.t()
  def phrase(cause) do
    case TerminalCause.match(cause) do
      {:ok, value} -> String.downcase(label(TerminalCause, value))
      :error -> dgettext("vocabulary", "no reason was recorded")
    end
  end
end
