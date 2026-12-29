## D1: translate at the edge

The new routes translate the OpenAI body to the gateway's chat params and
call `AiGateway.chat/3`, so admission, caps and metering stay in one
place. Tools and `tool_choice` map to the Messages shape; a `system`
message becomes `system`.

## D2: what is not translated

Only chat completions and embeddings; other OpenAI endpoints answer 404 in
OpenAI's error shape.
