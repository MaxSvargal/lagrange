defmodule LagrangeWeb.Gettext do
  @moduledoc """
  The kit's own words, translated from the kit's `priv/gettext`. A product's
  words go through the product's backend, named by `config :lagrange_web_kit,
  gettext:`; the locale is Gettext's global one, so both read alike.

      use Gettext, backend: LagrangeWeb.Gettext
  """
  use Gettext.Backend,
    otp_app: :lagrange_web_kit,
    priv: Path.expand("../../priv/gettext", __DIR__)

  @doc """
  The backend for words a product supplies, such as its gates' labels and its
  vocabulary: `config :lagrange_web_kit, gettext:`, else this one.
  """
  @spec words() :: module()
  def words, do: Application.get_env(:lagrange_web_kit, :gettext, __MODULE__)

  @doc "`msgid` in `domain` and the current locale: the kit's translation, else `words/0`'s."
  @spec translate(String.t(), String.t()) :: String.t()
  def translate(domain, msgid) do
    case lgettext(Gettext.get_locale(__MODULE__), domain, nil, msgid, %{}) do
      {:ok, text} -> text
      _default -> Gettext.dgettext(words(), domain, msgid)
    end
  end
end
