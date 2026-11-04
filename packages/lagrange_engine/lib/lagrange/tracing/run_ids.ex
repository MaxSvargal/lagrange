defmodule Lagrange.Tracing.RunIds do
  @moduledoc """
  The `otel_id_generator` that makes a run's trace id its run id
  (`observability/FR-004`). Inside `with_root/2` the next root
  span gets the run's UUID as its trace id and the UUID's low 64 bits as its
  span id; everywhere else it delegates to `otel_id_generator`.
  """
  @moduledoc tier: :public
  @behaviour :otel_id_generator

  @key {__MODULE__, :root}

  @doc "The run's `{trace_id, root_span_id}`."
  @spec ids(Ecto.UUID.t()) :: {non_neg_integer(), non_neg_integer()}
  def ids(run_id) do
    <<trace_id::unsigned-integer-size(128)>> = Ecto.UUID.dump!(run_id)
    {trace_id, Bitwise.band(trace_id, 0xFFFF_FFFF_FFFF_FFFF)}
  end

  @doc "Runs `fun` with the next root span's ids set to `run_id`'s."
  @spec with_root(Ecto.UUID.t(), (-> result)) :: result when result: var
  def with_root(run_id, fun) do
    Process.put(@key, ids(run_id))

    try do
      fun.()
    after
      Process.delete(@key)
    end
  end

  @impl :otel_id_generator
  def generate_trace_id do
    case Process.get(@key) do
      {trace_id, _span_id} -> trace_id
      nil -> :otel_id_generator.generate_trace_id()
    end
  end

  @impl :otel_id_generator
  def generate_span_id do
    case Process.delete(@key) do
      {_trace_id, span_id} -> span_id
      nil -> :otel_id_generator.generate_span_id()
    end
  end
end
