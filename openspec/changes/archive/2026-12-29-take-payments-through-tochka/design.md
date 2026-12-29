## Evidence

- Tochka's OpenAPI document, `https://enter.tochka.com/doc/openapi/swagger.json`
  (v1.104.2, read 2026-12-04): `POST /acquiring/v1.0/payments` and
  `payments_with_receipt`, `GET /acquiring/v1.0/payments/{operationId}`,
  `POST .../refund`, the `acquiringInternetPayment` webhook as an RS256 JWT,
  and the public key at `/doc/openapi/static/keys/public`.
- The sandbox `https://enter.tochka.com/sandbox/v2` with token
  `sandbox.jwt.token` answered a created payment with `operationId` and
  `paymentLink`, a read with `"amount":100.0,"status":"APPROVED"`, and a
  refund with `"isRefund":true,"orderId":"20"`.
- `enter.tochka.com` chains to the Russian Trusted Root CA (SHA-256
  D2:6D:2D:02:...:8E:CF:31), which no default trust store carries; curl
  failed with "self signed certificate in certificate chain".

## Context

Tochka's acquiring API (OpenAPI `Tochka.API` v1.104.2, read 2026-12-04):
production `https://enter.tochka.com/uapi`, sandbox
`https://enter.tochka.com/sandbox/v2` with the public token
`sandbox.jwt.token`, whose answers are fixed examples. Every call carries
`Authorization: Bearer <JWT key>`, a key the merchant issues in the
internet bank. Bodies are wrapped in `Data`.

## Decisions

### D1 One payment link per order attempt

`POST /acquiring/v1.0/payments` (or `/payments_with_receipt`, D4) with
`customerCode`, `merchantId` when set, `amount` in rubles as an exact
decimal, `purpose`, `redirectUrl`, `failRedirectUrl`, `paymentMode`
`["card", "sbp"]` and `paymentLinkId`. The ref is Tochka's
`operationId`; the redirect is `paymentLink`.

Tochka takes no idempotency key. `paymentLinkId` (at most 45 characters)
is `"<order id>-<attempt>"`, so a fetched payment names its order; an
order id too long for it is sent as the hash of the provider key and the
payment names no order.

### D2 Paid only from the fetched payment

`GET /acquiring/v1.0/payments/{operationId}` answers `Data.Operation[0]`.
`APPROVED`, `ON-REFUND`, `REFUNDED` and `REFUNDED_PARTIALLY` read
`:succeeded` (the money was taken), `EXPIRED` `:canceled`, `AUTHORIZED`
`:waiting_for_capture`, the rest `:pending`. Amounts come back as JSON
numbers in rubles and are converted to kopecks through their two-place
decimal form; the currency is RUB.

### D3 The webhook is a JWT checked against Tochka's key

The body is a bare RS256 JWT (`Content-Type: text/plain`). The provider
checks its signature against Tochka's published JWK
(`https://enter.tochka.com/doc/openapi/static/keys/public`), bundled, or
the JWK in `webhook_key` when the bank rotates it. A verified
`acquiringInternetPayment` for the configured `customerCode` names its
`operationId`; any other verified event is ignored; a bad signature is
`:unverified` and answered 400. Tochka sends webhooks only once the
merchant registers one and only for successful payments, so
`notifies?/0` is false and the sweep asks for 25 hours either way.

### D4 Receipts under a configured VAT type

`vat_type` (`none`, `vat0`, `vat5`, `vat7`, `vat10`, `vat22`, `vat105`,
`vat107`, `vat110`, `vat122`) turns on `/payments_with_receipt`: the
buyer's email as `Client`, one item per line at its unit price. An order
without an email is sent without a receipt and logged, as YooKassa does.

### D5 Refunds

`POST /acquiring/v1.0/payments/{operationId}/refund` with the amount.
The refund ref is `"<operationId>/<orderId>"`; its status is
`:succeeded` once the payment's `Order` lists a `refund` with that
`orderId`, `:pending` before. Tochka takes no idempotency key here
either: it refuses a refund past the payment's amount, so a repeated full
refund cannot take money twice.

### D6 Trust

Tochka's certificate chains to the Russian Trusted Root CA (SHA-256
`D2:6D:2D:02:31:B7:C3:9F:92:CC:73:85:12:BA:54:10:35:19:E4:40:5D:68:B5:BD:70:3E:97:88:CA:8E:CF:31`,
the same from the host and from gu-st.ru). The provider's requests trust
that root beside the system's.

## Skipped

Saved cards and subscriptions (Tochka's subscriptions are refunded only
in the internet bank), two-stage payments, and registering the webhook
through the API.
