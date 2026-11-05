defmodule Lagrange.Accounts.Locale do
  @moduledoc """
  The closed set of languages a person can read the product in.

  A type rather than a string, so an unsupported language cannot reach the
  renderer and produce a half-translated screen. Labels are each language's
  name in itself. A new language needs its catalogue in the
  product's gettext too.
  """
  @moduledoc tier: :public
  use Ash.Type.Enum,
    values: [
      en: [
        description: """
        The default, and the backfill for every account that existed before a
        person had a language: it is what they were already reading.
        """
      ],
      ru: [description: "Russian."]
    ]

  use Gettext, backend: Lagrange.Accounts.Gettext

  @impl Ash.Type.Enum
  def label(locale), do: Gettext.with_locale(Atom.to_string(locale), fn -> name(locale) end)

  @doc "The language a person reads when nothing says otherwise."
  @spec default() :: :en
  def default, do: :en

  @doc "Records `locale` as the language of the request this process serves."
  @spec put_current(t()) :: t() | nil
  def put_current(locale), do: Process.put(__MODULE__, locale)

  @doc "The language `put_current/1` recorded in this process, or `fallback`."
  @spec current(t() | nil) :: t()
  def current(fallback \\ nil), do: Process.get(__MODULE__) || fallback || default()

  defp name(:en), do: dgettext("language", "English")
  defp name(:ru), do: dgettext("language", "Russian")
end
