defmodule MyAppWeb.PaymentSettingsController do
  @moduledoc """
  The owner's view of payments: which providers take payment, in which
  mode and currencies, which secrets are set (never their values), and
  the exact address each provider sends notifications to.
  """

  use MyAppWeb, :controller

  alias PaymentProviders.Provider

  def show(conn, _params) do
    origin = origin(conn)

    providers =
      for provider <- Provider.listed() do
        %{
          id: provider.id(),
          name: provider.name(),
          configured: provider.configured?(),
          mode: provider.configured?() && provider.mode(),
          currencies: currencies(provider),
          secrets: Enum.map(provider.secrets(), &{&1, set?(&1)}),
          notification_url: origin <> "/payments/#{provider.id()}/webhook"
        }
      end

    render(conn, :show,
      providers: providers,
      vat_code: System.get_env("YOOKASSA_VAT_CODE"),
      fake: PaymentProviders.Providers.Fake.configured?()
    )
  end

  defp currencies(provider) do
    case provider.currencies() do
      :any -> "any"
      list -> Enum.join(list, ", ")
    end
  end

  defp set?(name), do: System.get_env(name) not in [nil, ""]

  defp origin(conn) do
    scheme = forwarded(conn, "x-forwarded-proto") || Atom.to_string(conn.scheme)

    case forwarded(conn, "x-forwarded-host") do
      nil -> "#{scheme}://#{conn.host}#{port(scheme, conn.port)}"
      host -> "#{scheme}://#{host}"
    end
  end

  defp forwarded(conn, header) do
    case get_req_header(conn, header) do
      [value | _] -> value |> String.split(",") |> hd() |> String.trim()
      [] -> nil
    end
  end

  defp port("http", 80), do: ""
  defp port("https", 443), do: ""
  defp port(_scheme, port), do: ":#{port}"
end
