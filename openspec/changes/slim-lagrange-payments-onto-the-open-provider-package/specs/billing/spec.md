## ADDED Requirements

### Requirement: `billing/FR-1955` - `lagrange_payments` keeps only the platform's files and takes the provider clients from the open package

`lagrange_payments` SHALL depend on the open provider package and SHALL
hold, besides its aliases, only its application module, `remote_ip.ex`,
its install task, its item declarations and its templates. The provider
clients, the fake provider, the HTTP, money, key, order-number, webhook,
body-reader, renewal, notification, period, proration, clock and config
modules SHALL come from the package.

#### Scenario: the clients come from the package {#billing/FR-1955/S1}
- **WHEN** `LagrangePayments.Providers.Stripe` is called through its alias
- **THEN** the call runs `PaymentProviders.Providers.Stripe` and answers the same as before

#### Scenario: no moved file remains {#billing/FR-1955/S2}
- **WHEN** the files of `packages/lagrange_payments/lib` are listed
- **THEN** each is the application module, `remote_ip.ex`, the install task or an alias of nothing but `defdelegate` lines

### Requirement: `billing/FR-1956` - each moved module keeps a deprecated alias for one window

Each moved public module SHALL keep a `LagrangePayments.*` alias that
delegates every public function and callback to the package's module,
and that is deprecated with the window's end date. A caller SHALL
compile and run unchanged, with a warning naming the replacement.

#### Scenario: a caller compiles with a warning {#billing/FR-1956/S1}
- **WHEN** a module calling `LagrangePayments.Money.new/2` is compiled
- **THEN** it compiles, the warning names `PaymentProviders.Money` and the end date, and the call returns the package's value

#### Scenario: a provider on the old behaviour still compiles {#billing/FR-1956/S2}
- **WHEN** a module with `@behaviour LagrangePayments.Provider` implementing every callback is compiled
- **THEN** it compiles with no missing-callback warning
