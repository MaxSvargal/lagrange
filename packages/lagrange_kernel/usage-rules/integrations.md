# Outside providers

An organization connects to outside providers (an SMS gateway, a mail
service) that the product declares; the platform keeps the connection,
checks it before use, delivers through it, counts its failures and pauses
it when it keeps failing.

## Declaring providers

```elixir
integrations do
  direction :pager, adapter: MyApp.Integrations.Pager
  provider :acme_sms, direction: :sms, adapter: MyApp.Integrations.AcmeSms
end
```

- A provider names a direction (`:sms`, `:mail`, `:payments` and `:sign_in` are the kernel's) and an
  adapter implementing `Lagrange.Integrations.Provider`.
- `direction` adds a product's own direction, with a
  `Lagrange.Integrations.Direction` that validates its messages
  (`platform/FR-295`).
- `stub?: true` marks a provider for development and test; a release in
  `:prod` neither lists nor uses it. `Lagrange.Integrations.Providers.Stub`
  is the kernel's stub: it posts to the connection's `url` setting, so a
  test answers it with `Req.Test`.

## Writing a provider adapter

```elixir
defmodule MyApp.Integrations.AcmeSms do
  @behaviour Lagrange.Integrations.Provider
  alias Lagrange.Integrations.{Context, Failure, Receipt}

  def settings_schema, do: [sender: [type: :string, required: true]]
  def secret_fields, do: [:api_key]

  def check(ctx), do: with({:ok, _} <- call(ctx, :check, %{}), do: :ok)

  def deliver(ctx, %{to: to, text: text}) do
    with {:ok, %{body: %{"id" => id}}} <- call(ctx, :deliver, %{to: to, text: text}),
         do: {:ok, %Receipt{external_id: id, status: :accepted}}
  end

  defp call(ctx, operation, form) do
    form = Map.put(form, :key, ctx.secrets[:api_key])

    case Context.request(ctx, operation, method: :post, url: "https://acme.test/#{operation}", form: form) do
      {:ok, response} -> {:ok, response}
      {:error, %{kind: :unauthorized}} -> {:error, %Failure{reason: "key refused", needs_person?: true}}
      {:error, error} -> {:error, %Failure{reason: to_string(error.kind)}}
    end
  end
end
```

- The adapter gets a `Lagrange.Integrations.Context`, never the connection:
  its `settings`, the revealed `secrets` and the message's `reference`. (advisory: the adapter behaviour passes only the context)
- Every outside call goes through `Context.request/3`. It leaves one
  exchange entry naming the connection and the reference, with the
  credentials masked (`platform/FR-292`, `platform/FR-284`);
  `sensitive_keys/0` names more body keys to mask.
- A `Lagrange.Integrations.Failure` says what the platform does next:
  - `permanent?: true`: trying the same message again cannot help.
  - `needs_person?: true`: a person must act, such as refused credentials;
    the connection pauses at once with the failure's `reason`.
  - `retry_after:`: the provider's hint in seconds.
  - neither flag: the failure may pass later.

## Delivering

```elixir
{:ok, receipt} = Lagrange.Integrations.deliver(tenant_id, :sms, %{to: phone, text: text})
{:ok, receipt} = Lagrange.Integrations.deliver(tenant_id, :sms, message, connection: id)
```

- `Lagrange.Integrations.deliver/4` goes through the named connection, or
  the organization's default active one for the direction. It answers
  `{:error, :no_connection}` when there is none in the caller's
  organization, `{:error, :paused}` for a paused one, and
  `{:error, %Lagrange.Integrations.Failure{}}` when the connection is a
  draft, the message is not valid for the direction, or the provider
  failed. `reference:` is the message's stable id, generated when absent.
- `Lagrange.Integrations.deliverable?/2` answers whether the organization
  has an active default connection for a direction.
- Each failure adds one to the connection's `failure_count`, atomically; a
  success resets it. At `config :lagrange_kernel, Lagrange.Integrations,
  failure_limit:` failures in a row (5 by default), or at once on
  `needs_person?`, the connection pauses with the reason. The members who
  asked for the platform subject `:integration_failing` are told once,
  after the pause commits (`platform/FR-293`). A member resumes it.
- `Lagrange.Integrations.Directions.Sms.segments/1` counts the parts an SMS
  text takes (GSM-7 or UCS-2), for showing the cost before sending.

## Using a provider by call

```elixir
Lagrange.Integrations.use(tenant_id, :payments, fn adapter, ctx ->
  MyApp.Checkout.start(adapter, ctx, order)
end)
```

- `:payments` and `:sign_in` are the kernel's directions used by call
  (`platform/FR-362`); a product declares its own with `use: :call`. Their
  providers need no `deliver/2`, and `deliver/4` refuses them.
- `use/4` finds the connection as `deliver/4` does (`connection:` or the
  default active one; `:no_connection`, `:paused`), reveals its credentials
  into the context for this call only, and returns `fun`'s answer. Requests
  through `Context.request/3` are logged masked; an
  `{:error, %Failure{}}` answer counts toward the pause.
- With `lagrange_payments` present, declare a payments provider with its
  kernel adapter, `provider :stripe, direction: :payments, adapter:
  Lagrange.Integrations.Providers.Payments.Stripe` (also `YooKassa`,
  `Tochka`, `AmeriaBank`), and call it with
  `adapter.call(ctx, :start, [order, return_url, key])`: the provider reads
  the connection's credentials, never the release's, and each request is
  logged masked. (advisory: the provider list grows with the adapters)
- Before offering a paid feature, ask `Integrations.missing(tenant_id,
  %{direction: :payments, features: [:recurring], currency: "RUB"})`: `[]`
  means a connection already meets it, else the providers to offer.
- Plug `Lagrange.Integrations.Callback` into the product's pipeline
  (`plug Lagrange.Integrations.Callback, handlers: [payments: orders]`)
  after the plug that assigns `tenant_id`; it answers only
  `POST /_integrations/...` and passes every other request on. Give
  the provider `/_integrations/payments/<connection id>` as its callback
  URL. Never act on a callback's body: the adapter fetches the payment
  again with that connection's credentials. A controller that routes
  callbacks itself calls `Lagrange.Integrations.Callback.handle/5` and
  sends the status it answers. (advisory: a product's routing is its own)

## The SMS channel

```elixir
notifications do
  channel :sms, adapter: Lagrange.Integrations.Channels.Sms
end
```

- A notification on `:sms` goes to the person's enabled `:sms` messenger
  link, through the organization's default SMS connection.
- An organization without an active default SMS connection, or with a
  paused one, gets the notification by email instead (`accounts/FR-093`).
- The text is the sender's rendered title, cut to `config :lagrange_kernel,
  Lagrange.Integrations, sms_parts:` parts (1 by default).
- A failure that may pass later is held and tried again; any other is
  logged and counted on the connection.

## The SMTP provider

```elixir
integrations do
  provider :smtp, direction: :mail, adapter: Lagrange.Integrations.Providers.Smtp
end
```

- Settings: `relay`, `port` (465 by default), `tls` (`:ssl`, the default, or
  `:starttls`), `username`, `from_address` and `from_name`. The password is
  a declared secret.
- The relay name is resolved and each address checked by
  `Lagrange.Http.Destination.address/2` before a socket opens: a private or
  loopback address leaves the connection in draft with "address not
  allowed" (`platform/FR-306`).
- TLS always verifies the certificate and its name against the relay name;
  there is no setting to turn it off (`platform/FR-307`). Authorities come
  from `config :lagrange_kernel, Lagrange.Integrations.Providers.Smtp,
  cacerts:`, the system's when unset. (advisory: the SMTP provider has no verify-off option to scan for)
- `check/1` logs in and closes; a refused login keeps the connection in
  draft. `deliver/2` sends from `from_address`, with `Message-ID` built from
  the reference. A 5xx reply is permanent, 535 or 530 needs a person, a 4xx
  or a connection failure may pass (`platform/FR-308`).
- Each check and delivery is one exchange log entry with the server, port,
  TLS mode, sender, recipient count, size and reply, without the password
  in any form the login used (`platform/FR-310`).
- Presets are product data, not platform code: a product fills its form
  from maps such as `%{relay: "smtp.example.test", port: 465, tls: :ssl}`.

## The mail channel

```elixir
notifications do
  channel :email, adapter: Lagrange.Integrations.Channels.Mail
end
```

- A notification by email for a member goes through the organization's
  default active `:mail` connection (`platform/FR-309`).
- No connection, a paused one, or a failed delivery: the notification is
  sent once through the platform's mailer instead; a failed delivery is
  logged.
- Sign-in and account mail never pass through a notification channel and
  always leave through the platform's mailer. (advisory: the mailer path is the platform's, a product could still call a channel)

## What the product writes, what it gets

- Writes: the `integrations` declaration, one adapter per provider, and the
  `:sms` or `:email` channel line to notify through a connection.
- Gets: connections and their lifecycle, encrypted credentials, the check
  before activation, one default per direction, the masked exchange log,
  the failure count and the pause with its notification, and the SMS
  and mail channels.

## Extension points

- `Lagrange.Integrations.Provider`: a new provider.
- `Lagrange.Integrations.Direction`: a product's own direction.
- `Lagrange.Accounts.Notification.Channel`: a notification channel over a
  direction, with `available_for?/1` answering per organization.
