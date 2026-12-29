## 1. Code

- [x] 1.1 Write `hosting/FR-1955/S1` and `hosting/FR-1955/S2` first in `packages/lagrange_hosting/test/lagrange/hosting/web/ai_gateway_openai_test.exs` with the model faked, then add the two routes and the translation beside `packages/lagrange_hosting/lib/lagrange/hosting/web/ai_gateway.ex`. {tokens: 80000}
      The routes sit under the gateway's mount, so a client's `OPENAI_BASE_URL` is the gateway URL followed by `/v1` (`/gateway/v1/v1/chat/completions`); the existing `/chat` and `/embeddings` keep their paths. The translation is `Lagrange.Hosting.Web.AiGateway.OpenAi`; embeddings answer base64 when `encoding_format` asks, as the official SDKs do by default. Written without a compile or a run: the orchestrator runs the test and the injections below.
      Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/web/ai_gateway/open_ai.ex -- `send_data(ref, "[DONE]")` removed
      Caught-by: packages/lagrange_hosting/test/lagrange/hosting/web/ai_gateway_openai_test.exs -- "a streamed chat completion is data chunks joining to the reply, then [DONE], metered once"
      Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/web/ai_gateway/open_ai.ex -- `error(:unknown_token)` answering status 502
      Caught-by: packages/lagrange_hosting/test/lagrange/hosting/web/ai_gateway_openai_test.exs -- "an embeddings request with a refused token is 401 with an OpenAI error object"

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run the gates for `lagrange_hosting`. {tokens: 5000}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
  Moved: the suites, the `affected` step and the prepush of this task run once for all, in task 49.1 of `verify-finished-changes-on-their-hosts`.
