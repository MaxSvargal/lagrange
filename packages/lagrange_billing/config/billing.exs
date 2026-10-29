import Config

config :lagrange_billing, ash_domains: [Lagrange.Billing]

config :lagrange_kernel, Lagrange.Tenancy.Tenant,
  period_platform_tokens: Lagrange.Billing.Calculations.PeriodPlatformTokens
