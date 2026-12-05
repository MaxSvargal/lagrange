defmodule Lagrange.Hosting.KnownHosts do
  @moduledoc """
  The hosts an application may be granted without asking the person:
  the APIs of well-known services, each on 443.

  ⚠️ The list is closed and lives in code so it changes only by review. A
  declared host not on it is granted on request unless the person revoked it.

  Each entry is one exact host on one port; there are no wildcards, because a
  wildcard is a way around the person.
  """
  @moduledoc tier: :public

  alias ExSandbox.Egress.Allowlist
  alias ExSandbox.Egress.HostAliases

  @hosts MapSet.new([
           {"api.stripe.com", 443},
           {"api.yookassa.ru", 443},
           {"servicestest.ameriabank.am", 443},
           {"services.ameriabank.am", 443},
           {"testpayments.ameriabank.am", 443},
           {"payments.ameriabank.am", 443},
           {"enter.tochka.com", 443},
           {"api.sendgrid.com", 443},
           {"api.mailgun.net", 443},
           {"api.postmarkapp.com", 443},
           {"api.resend.com", 443},
           {"api.twilio.com", 443},
           {"api.openai.com", 443},
           {"api.anthropic.com", 443},
           {"hooks.slack.com", 443},
           {"api.github.com", 443},
           {"maps.googleapis.com", 443}
         ])

  @doc "Whether `host` on `port` may be granted without asking."
  @spec member?(String.t(), non_neg_integer()) :: boolean()
  def member?(host, port) when is_binary(host),
    do: MapSet.member?(@hosts, {String.downcase(host), port})

  def member?(_host, _port), do: false

  @doc """
  The one check a host an application needs passes before it is granted
  (`sandbox/FR-246`): `{:refuse, why}` for a host no application may reach,
  `:grant` for one on the closed list, `:ask` for any other.
  """
  @spec decide(String.t(), pos_integer()) :: :grant | :ask | {:refuse, String.t()}
  def decide(host, port) do
    case Allowlist.parse(["#{host}:#{port}"], HostAliases.detect()) do
      {:error, refusal} -> {:refuse, Allowlist.describe(refusal)}
      {:ok, _parsed} -> if member?(host, port), do: :grant, else: :ask
    end
  end
end
