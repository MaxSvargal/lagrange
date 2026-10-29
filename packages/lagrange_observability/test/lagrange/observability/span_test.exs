defmodule Lagrange.Observability.SpanTest do
  # observability/FR-003
  use ExUnit.Case, async: true

  alias Lagrange.Observability.Metadata

  @prefix [:lagrange, :test, :span]

  @tag subject: "Lagrange.Observability.Metadata/prompt-string-struct-never-survive"
  test "a prompt string and a struct never survive as metadata" do
    meta =
      Metadata.new(%{
        tenant_id: Ecto.UUID.generate(),
        step: :plan,
        model: "write me a page about secrets",
        tool: %URI{host: "example.test"},
        prompt: "dropped key",
        attempt: 2
      })

    assert meta.step == :plan
    assert meta.attempt == 2
    assert meta.model == :redacted
    assert meta.tool == :redacted
    refute Map.has_key?(meta, :prompt)
  end

  @tag subject: "Lagrange.Observability.Metadata/raise-stops-span-outcome-error"
  test "a raise stops the span with outcome :error, emits exception and reraises" do
    parent = self()
    handler = "span-test-#{inspect(parent)}"

    :telemetry.attach_many(
      handler,
      [@prefix ++ [:stop], @prefix ++ [:exception]],
      fn event, _measurements, meta, _ -> send(parent, {event, meta}) end,
      nil
    )

    on_exit(fn -> :telemetry.detach(handler) end)

    assert_raise ArgumentError, fn ->
      Lagrange.Observability.span(@prefix, %{step: :plan}, fn -> raise ArgumentError end)
    end

    assert_received {[:lagrange, :test, :span, :stop],
                     %{outcome: :error, error_kind: ArgumentError}}

    assert_received {[:lagrange, :test, :span, :exception], %{error_kind: ArgumentError}}
  end
end
