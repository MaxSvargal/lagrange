defmodule Axonn.Observability.Effects.NotifyOperators do
  @moduledoc """
  The `:notify_operators` effect (`observability/FR-005`): mails every
  enabled operator that an alert fired. The mail names the rule and its
  burn, nothing a tenant wrote.
  """
  @moduledoc tier: :internal
  @behaviour Axonn.Resource.Effect

  import Swoosh.Email

  require Ash.Query
  require Logger

  alias Axonn.Observability.Alert

  @impl true
  def run(%{"id" => id}, _context) do
    case Ash.get(Alert, id, authorize?: false) do
      {:ok, %Alert{state: :firing} = alert} ->
        Enum.each(recipients(), &deliver(&1, alert))

      {:ok, _resolved} ->
        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp recipients do
    Axonn.Operators.Operator
    |> Ash.Query.filter(is_nil(disabled_at))
    |> Ash.read!(authorize?: false)
    |> Enum.map(&to_string(&1.email))
  end

  defp deliver(address, alert) do
    email =
      new()
      |> from(Axonn.Mailer.Identity.from())
      |> to(address)
      |> subject("Alert firing: #{alert.rule}")
      |> text_body("""
      #{alert.rule} is firing since #{DateTime.to_iso8601(alert.fired_at)}.
      Burn: #{format_burn(alert.burn)}.
      """)

    case Axonn.Mailer.deliver(email) do
      {:ok, _metadata} -> :ok
      {:error, reason} -> Logger.warning("alert mail was not delivered: #{inspect(reason)}")
    end
  end

  defp format_burn(nil), do: "unknown"
  defp format_burn(burn), do: :erlang.float_to_binary(burn / 1, decimals: 1)
end
