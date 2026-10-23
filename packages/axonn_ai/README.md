# AxonnAi

A chat and an assistant for an Axonn application. Every model call goes
through the platform's AI gateway with the application's own
`AXONN_AI_TOKEN`; the gateway holds the provider's key, meters the tokens
to the owner and stops at the monthly cap. The application never holds a
provider key.

```bash
mix axonn_ai.install.chat
mix axonn_ai.install.assistant
```

The library holds what every application shares:

- `AxonnAi.Gateway`: a streamed chat reply and embeddings from the gateway.
- `AxonnAi.Chat`: one turn of a conversation, running the tools the model
  calls; a tool that would change data answers with a proposal.
- `AxonnAi.Limiter`: messages per person per hour.
- `AxonnAi.Fake`: the gateway for the application's tests, without the
  network.

The installers write what the application owns: the conversation and message
resources, `/chat`, the owner's `/owner/chats` page, the assistant's tools
and their tests.

## Configuration

`AXONN_AI_GATEWAY` and `AXONN_AI_TOKEN` are set by the platform. In tests:

```elixir
config :axonn_ai, req_options: [plug: AxonnAi.Fake]
```
