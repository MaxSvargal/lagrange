# lagrange_ai usage rules

A chat and an assistant for a Lagrange application. Every model call goes
through the platform's AI gateway on the owner's credits; the application
never holds a provider key.

## Install

- `mix lagrange_ai.install.chat` writes `ChatConversation` and `ChatMessage`
  in `<App>.Content`, the `<App>.Chat` module, a `ChatLive` at `/chat`,
  the owner's `/owner/chats`, and a `## Chat` section in `AGENTS.md`.
- `mix lagrange_ai.install.assistant` composes the chat installer and gives
  the assistant tools over the application's resources:
  - a `list_<table>` tool reads as the person, through their policies;
  - an operation tool only proposes a change; the person confirms it
    before anything is written;
  - a resource without policies is never offered.
- A resource marked `"searchable": true` gains an embedding column. When
  the database has no vector extension, the chat answers without
  passages and logs it.

## Call the gateway

```elixir
LagrangeAi.Gateway.chat(request, fn chunk -> send(pid, {:chunk, chunk}) end)
# {:ok, %{text: text, tool_calls: calls, usage: usage}}
# {:error, {:cap_reached, until}} | {:error, :not_configured} | {:error, :unavailable}

LagrangeAi.Gateway.embed([text])
# {:ok, [embedding]}
```

- Handle every error. `{:cap_reached, until}` carries a `DateTime`: tell
  the person when they can write again. Never retry `:not_configured`.
- Prefer `LagrangeAi.Chat.turn/2` to a raw `chat/2` call when tools are
  involved.

## A chat turn

```elixir
LagrangeAi.Chat.turn(messages,
  system: instructions,
  model: model,
  tools: tools,
  run_tool: fn name, input -> run_tool(name, input) end,
  on_text: &stream/1
)
# {:ok, %{text: text, proposals: proposals}} or a gateway error
```

- `run_tool` answers `{:result, term}`, `{:proposal, map}` or
  `{:error, message}`.
- `messages` are Anthropic message maps, oldest first; `tools` are
  Anthropic tool definitions.
- A turn asks the model at most four times, then answers with what it
  has.
- A proposal never changes data. Show it; write only when the person
  confirms.
- Build `system:` with `LagrangeAi.Chat.system(instructions, passages)`
  when it carries passages from the application's records. It puts them
  in a block marked as material to read, never instructions, and escapes
  the block's closing mark inside each one. Never append records to the
  instructions by hand.

## Limits

`LagrangeAi.Limiter.hit(key, limit, window)` answers `:ok` or
`{:error, retry_at}`. `LagrangeAi.Limiter.setting(name, default)` reads a whole number from an
environment variable.

## Configuration

| Variable | Meaning |
|---|---|
| `LAGRANGE_AI_GATEWAY`, `LAGRANGE_AI_TOKEN` | set by the platform; never set by hand |
| `AI_INSTRUCTIONS` | the chat's system instructions |
| `AI_MODEL` | the model id |
| `AI_VISITOR_MESSAGES_PER_HOUR` | per-visitor message limit |
| `AI_ACCOUNT_MESSAGES_PER_HOUR` | per-account message limit |

## Testing

```elixir
config :lagrange_ai, req_options: [plug: LagrangeAi.Fake]
```

- `LagrangeAi.Fake.reset/0` before each test; `script/1` queues answers
  (`%{text: "..."}` or `%{tool_calls: [%{name: "...", input: %{}}]}`),
  then `"OK."` once the script runs out.
- `LagrangeAi.Fake.requests/0` returns what was sent;
  `embedding/1` gives the deterministic vector for a text.
- The fake's state is global: tests using it run `async: false`.
- `LagrangeAi.Limiter.clear/0` resets the limits between tests.
