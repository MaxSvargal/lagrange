defmodule Lagrange.Hosting.PaymentWebhookNamesTest do
  @moduledoc """
  `sandbox/FR-245`: the webhook path and the events the platform registers
  are the installed application's, read from `LagrangePayments`, never a copy.
  """
  use ExUnit.Case, async: true

  @umbrella Path.expand("../../../../..", __DIR__)
  @literals ["/webhooks/stripe", "checkout.session.completed"]

  describe "sandbox/FR-245" do
    @tag subject:
           "Lagrange.Hosting.Workers.RegisterPaymentWebhook/platform-module-spells-package-s-webhook-path"
    test "no platform module spells the package's webhook path or events" do
      offenders =
        "apps/*/lib/**/*.ex"
        |> then(&Path.wildcard(Path.join(@umbrella, &1)))
        |> Enum.map(&Path.relative_to(&1, @umbrella))
        |> Enum.filter(&String.contains?(File.read!(Path.join(@umbrella, &1)), @literals))

      assert offenders == [],
             "read these from LagrangePayments instead: #{inspect(offenders)}"
    end

    @tag subject:
           "Lagrange.Hosting.Workers.RegisterPaymentWebhook/registration-asks-events-application-confirms"
    test "registration asks for the events the application confirms" do
      assert "checkout.session.completed" in PaymentProviders.Providers.Stripe.events()
      assert LagrangePayments.webhook_path() == "/webhooks/stripe"
    end
  end
end
