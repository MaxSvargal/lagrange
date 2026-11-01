defmodule MyApp.Billing do
  @moduledoc "Subscriptions to the application's plans."

  use Ash.Domain, otp_app: :my_app

  resources do
    resource MyApp.Billing.Subscription
    resource MyApp.Billing.Charge
    resource MyApp.Billing.PaymentMethod
    resource MyApp.Billing.Notice
  end
end
