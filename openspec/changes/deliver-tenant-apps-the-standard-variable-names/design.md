## Context

Hosting writes an environment's variables in three places:
`Credentials` (database and secret), `ApplicationEnv` (settings,
secrets, the AI token) and `MaterializedApp` (a slot's own boot). Each
writes both `LAGRANGE_` and `AXONN_` names. The Axonn draft wants the
standard names only.

Reuse record: the existing env file writers, `reads_credential?/1`'s
source check, `AiToken.deliverables/1`, the kit object store's
credentials. New: name lists.

## Decisions

### D1 `DATABASE_URL` built from the credential

`ecto://<role>:<secret>@<host_from_sandbox>:<port>/<database>`, with
the secret URL-encoded. A socket-directory host is written as
`?socket_dir=`. Alternative: keep separate `PG*` names (rejected: not
what `phx.new`'s `runtime.exs` reads).

### D2 Old names by source check, not by date

`reads_old_names?/1` widens `reads_credential?/1` to every old name
(`LAGRANGE_DB_`, `AXONN_DB_`, `LAGRANGE_SECRET_KEY_BASE`,
`AXONN_SECRET_KEY_BASE`, `LAGRANGE_AI_`, `AXONN_AI_`). Old names are
written only when it is true. The Axonn draft removes old names
outright; this keeps a deployed application booting until Axonn's
generator rewrites it, and writes nothing old for a new one.

### D3 `OPENAI_BASE_URL` ends in `/v1`

OpenAI clients append `/chat/completions` to the base URL, so the value
is the gateway URL plus `/v1`, where the approved change serves the
routes.

### D4 OTEL endpoint from the platform's collector

`OTEL_EXPORTER_OTLP_ENDPOINT` is the platform collector's address
reachable from the sandbox network, from `config :lagrange_hosting,
:otel_endpoint`; unset writes nothing.

## Risks

- A deployed app that reads old names and is never regenerated keeps
  them; the source check finds it, and a weekly report can list them.

## Open questions

1. **Remove old names outright, or only where unread?** Options: (a)
   remove now, as the Axonn draft says, after Axonn deletes the apps
   that read them (its D6); (b) write them only for an application whose
   `runtime.exs` reads them. Recommendation: (b). No person's deployed
   site stops booting on a platform update, and a new app never sees
   them. It agrees with `take-the-product-name-out-of-the-packages`,
   which keeps the generated-app variables until no stored application
   reads them.
