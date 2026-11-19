# Outside providers

An organization connects to outside providers (an SMS gateway, a mail
service) that the product declares; the platform keeps the connection,
checks it before use and delivers through it.

## Declaring providers

```elixir
integrations do
  provider :acme_sms, direction: :sms, adapter: MyApp.Integrations.AcmeSms
end
```

- A provider names a direction (`:sms` and `:mail` are the kernel's) and an
  adapter implementing `Lagrange.Integrations.Provider`.
- `stub?: true` marks a provider for development and test; a release in
  `:prod` neither lists nor uses it.

## Delivering

```elixir
{:ok, receipt} = Lagrange.Integrations.deliver(tenant_id, :sms, %{to: phone, text: text})
{:ok, receipt} = Lagrange.Integrations.deliver(tenant_id, :sms, message, connection: id)
```

- `Lagrange.Integrations.deliver/4` goes through the named connection, or
  the organization's default for the direction. It answers
  `{:error, :no_connection}` when there is none in the caller's
  organization, and `{:error, %Lagrange.Integrations.Failure{}}` when the
  connection is not active or the message is not valid for the direction.
- `Lagrange.Integrations.Directions.Sms.segments/1` counts the parts an SMS
  text takes (GSM-7 or UCS-2), for showing the cost before sending.
