# LagrangeAi

A chat and an assistant for a Lagrange application. Every model call goes
through the platform's AI gateway with the application's own
`LAGRANGE_AI_TOKEN`; the gateway holds the provider's key, meters the tokens
to the owner and stops at the monthly cap. The application never holds a
provider key.

```bash
mix lagrange_ai.install.chat
mix lagrange_ai.install.assistant
```

The library holds what every application shares:

- `LagrangeAi.Gateway`: a streamed chat reply and embeddings from the gateway.
- `LagrangeAi.Chat`: one turn of a conversation, running the tools the model
  calls; a tool that would change data answers with a proposal.
- `LagrangeAi.Limiter`: messages per person per hour.
- `LagrangeAi.Fake`: the gateway for the application's tests, without the
  network.

The installers write what the application owns: the conversation and message
resources, `/chat`, the owner's `/owner/chats` page, the assistant's tools
and their tests.

## Configuration

`LAGRANGE_AI_GATEWAY` and `LAGRANGE_AI_TOKEN` are set by the platform. In tests:

```elixir
config :lagrange_ai, req_options: [plug: LagrangeAi.Fake]
```
