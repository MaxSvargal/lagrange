defmodule Lagrange.Observability.Effects.NotifyOperators do
  @moduledoc """
  The `:notify_operators` effect (`observability/FR-005`): mails every
  enabled operator that an alert fired, then posts it to the operator chat
  when one is configured. The text names the rule and its burn, nothing a
  tenant wrote; `host.drift` lists role and task, never the diff
  (`deployment/FR-033`).
  """
  @moduledoc tier: :internal
  @behaviour Lagrange.Resource.Effect

  import Swoosh.Email

  require Ash.Query
  require Logger

  alias Lagrange.Accounts.Notification.Telegram
  alias Lagrange.Observability.Alert
  alias Lagrange.Observability.HostDrift

  @max_findings 10

  @impl true
  def run(%{"id" => id}, _context) do
    case Ash.get(Alert, id, authorize?: false) do
      {:ok, %Alert{state: :firing} = alert} ->
        Enum.each(recipients(), &deliver(&1, alert))
        post_to_chat(alert)
        :ok

      {:ok, _resolved} ->
        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp recipients do
    Lagrange.Operators.Operator
    |> Ash.Query.filter(is_nil(disabled_at))
    |> Ash.read!(authorize?: false)
    |> Enum.map(&to_string(&1.email))
  end

  defp deliver(address, alert) do
    email =
      new()
      |> from(Lagrange.Mailer.Identity.from())
      |> to(address)
      |> subject("Alert firing: #{alert.rule}")
      |> text_body("""
      #{alert.rule} is firing since #{DateTime.to_iso8601(alert.fired_at)}.
      Burn: #{format_burn(alert.burn)}.
      """)

    case Lagrange.Mailer.deliver(email) do
      {:ok, _metadata} -> :ok
      {:error, reason} -> Logger.warning("alert mail was not delivered: #{inspect(reason)}")
    end
  end

  defp post_to_chat(alert) do
    chat_id = Telegram.operator_chat_id()

    if Telegram.available?() and chat_id not in [nil, ""] do
      case Telegram.send_message(chat_id, chat_text(alert)) do
        :ok ->
          :ok

        {:error, error} ->
          Logger.warning(
            "alert post to the operator chat failed: #{Lagrange.Http.describe(error)}"
          )
      end
    end
  end

  defp chat_text(%Alert{rule: "host.drift"} = alert) do
    findings =
      case HostDrift.read() do
        nil -> []
        summary -> summary.findings
      end

    lines =
      findings
      |> Enum.take(@max_findings)
      |> Enum.map(&"#{field(&1, "role")} : #{field(&1, "task")} (#{field(&1, "status")})")

    Enum.join(
      [escape("#{alert.rule} is firing.") | Enum.map(lines, &escape/1)] ++ [escape(admin_url())],
      "\n"
    )
  end

  defp chat_text(alert),
    do: escape("#{alert.rule} is firing. Burn: #{format_burn(alert.burn)}.")

  defp field(finding, key), do: to_string(finding[key] || "")

  defp admin_url do
    base =
      Lagrange.Config.get_env(:lagrange_kernel, :admin_base_url) ||
        Lagrange.Accounts.IdentityUrl.admin_default() || ""

    String.trim_trailing(base, "/") <> "/observability"
  end

  defp escape(text), do: Plug.HTML.html_escape(text)

  defp format_burn(nil), do: "unknown"
  defp format_burn(burn), do: :erlang.float_to_binary(burn / 1, decimals: 1)
end
