defmodule Axonn.Accounts.Locale do
  @moduledoc """
  The closed set of languages a person can read the product in.

  A type rather than a string, so an unsupported language cannot reach the
  renderer and produce a half-translated screen. Labels are each language's
  name in itself. A new language needs its catalogue under
  `apps/axonn_web/priv/gettext/` too.
  """
  use Ash.Type.Enum,
    values: [
      en: [
        label: "English",
        description: """
        The default, and the backfill for every account that existed before a
        person had a language: it is what they were already reading.
        """
      ],
      ru: [
        label: "Русский",
        description: "Russian."
      ]
    ]

  @doc "The language a person reads when nothing says otherwise."
  @spec default() :: :en
  def default, do: :en
end
