defmodule LagrangeMedia.Providers.Fake do
  @moduledoc """
  A media provider that completes, fails or times out a job on command
  (`model-access/FR-045`), with every modality and operation.

  Jobs live in one process for the node, started on first use. A request,
  or the provider's options, with `fake: :at_once` is answered by `submit/2`
  with its result. A
  result's bytes are generated as they are streamed, `:size` bytes of them
  (`request[:size]`, 1024 by default). Webhooks are signed with
  `opts[:secret]` as HMAC-SHA256 in `x-fake-signature`.
  """
  @moduledoc tier: :public

  @behaviour LagrangeMedia.Provider

  alias LagrangeMedia.Cost

  @chunk 64 * 1024
  @header "x-fake-signature"
  @media_types %{
    image: "image/png",
    video: "video/mp4",
    speech: "audio/mpeg",
    avatar: "video/mp4",
    transcription: "application/json"
  }

  @impl true
  def id, do: "fake"

  @impl true
  def operations do
    %{
      image: [:generate, :remove_background],
      video: [:generate],
      speech: [:generate],
      avatar: [:generate],
      transcription: [:transcribe]
    }
  end

  @impl true
  def guarantees do
    %{
      per_call_tracing: {:provided, "each job is one submission and one record"},
      consumption_measurement: {:provided, "the fake reports the units it charged"},
      cost_basis: {:provided, "priced by the platform from the rate card per unit"}
    }
  end

  @impl true
  def estimate(request, _opts), do: {:ok, cost(request)}

  @impl true
  def submit(request, opts) do
    ref = "fake-" <> Base.url_encode64(:crypto.strong_rand_bytes(9), padding: false)
    put(ref, %{request: request, status: :running})

    if (request[:fake] || opts[:fake]) == :at_once do
      complete(ref)
      {:ok, {:done, result(request, %{})}}
    else
      {:ok, {:job, ref}}
    end
  end

  @impl true
  def status(ref, _opts) do
    case get(ref) do
      nil -> {:error, :not_found}
      job -> {:ok, job.status}
    end
  end

  @impl true
  def cancel(ref, _opts) do
    case get(ref) do
      nil -> {:error, :not_found}
      %{status: :running} -> put(ref, %{status: {:failed, :cancelled}})
      _finished -> :ok
    end
  end

  @impl true
  def verify_webhook(raw_body, headers, opts) do
    with secret when is_binary(secret) <- opts[:secret],
         {_, given} <- List.keyfind(headers, @header, 0),
         expected = sign(raw_body, secret),
         true <- byte_size(given) == byte_size(expected) and :crypto.hash_equals(given, expected) do
      :ok
    else
      _ -> {:error, :unverified}
    end
  end

  @impl true
  def parse_webhook(%{"job" => ref, "status" => status} = payload, _opts) do
    case status do
      "running" -> {:ok, %{ref: ref, status: :running}}
      "succeeded" -> {:ok, %{ref: ref, status: {:done, decode(payload["result"])}}}
      "failed" -> {:ok, %{ref: ref, status: {:failed, failure(payload)}}}
      other -> {:error, {:unknown_status, other}}
    end
  end

  def parse_webhook(_payload, _opts), do: {:error, :malformed}

  @impl true
  def fetch_result(%{size: size}, _opts) when is_integer(size) and size >= 0,
    do: {:ok, Stream.unfold(size, &chunk/1)}

  def fetch_result(_result, _opts), do: {:error, :no_result}

  @doc "Completes job `ref`; `overrides` replace fields of its result (`:size`, `:cost`, `:words`)."
  @spec complete(String.t(), map()) :: :ok
  def complete(ref, overrides \\ %{}) do
    job = get(ref)
    put(ref, %{status: {:done, result(job.request, overrides)}})
  end

  @doc """
  Fails job `ref` with `reason`, having charged `charged` (a `Cost`, or `nil`
  for nothing); a charge is reported as `{:failed, {reason, cost}}`.
  """
  @spec fail(String.t(), term(), Cost.t() | nil) :: :ok
  def fail(ref, reason, charged \\ nil)
  def fail(ref, reason, nil), do: put(ref, %{status: {:failed, reason}, charged: nil})

  def fail(ref, reason, %Cost{} = charged),
    do: put(ref, %{status: {:failed, {reason, charged}}, charged: charged})

  @doc "Times job `ref` out: it fails with `:timed_out`."
  @spec time_out(String.t()) :: :ok
  def time_out(ref), do: put(ref, %{status: {:failed, :timed_out}})

  @doc "What job `ref` charged when it failed, if anything."
  @spec charged(String.t()) :: Cost.t() | nil
  def charged(ref), do: get(ref)[:charged]

  @doc "The webhook body and headers reporting job `ref`'s status, signed with `secret`."
  @spec webhook(String.t(), String.t()) :: {binary(), LagrangeMedia.Provider.headers()}
  def webhook(ref, secret) do
    body = ref |> get() |> payload(ref) |> Jason.encode!()
    {body, [{"content-type", "application/json"}, {@header, sign(body, secret)}]}
  end

  defp payload(%{status: :running}, ref), do: %{"job" => ref, "status" => "running"}

  defp payload(%{status: {:done, result}}, ref),
    do: %{"job" => ref, "status" => "succeeded", "result" => encode(result)}

  defp payload(%{status: {:failed, {reason, %Cost{} = charged}}}, ref),
    do: Map.put(payload(%{status: {:failed, reason}}, ref), "charged", encode_cost(charged))

  defp payload(%{status: {:failed, reason}}, ref),
    do: %{"job" => ref, "status" => "failed", "reason" => to_string(reason)}

  defp failure(%{"reason" => reason} = payload) do
    case decode_cost(payload["charged"]) do
      nil -> reason
      charged -> {reason, charged}
    end
  end

  defp result(request, overrides) do
    modality = request.modality

    %{
      media_type: @media_types[modality],
      size: request[:size] || 1024,
      cost: cost(request)
    }
    |> Map.merge(if modality == :transcription, do: transcript(request), else: %{})
    |> Map.merge(overrides)
  end

  defp transcript(request) do
    text = request[:transcript] || "hello world"
    %{text: text, words: words(text)}
  end

  defp words(text) do
    text
    |> String.split()
    |> Enum.with_index()
    |> Enum.map(fn {word, i} -> %{word: word, start: i * 0.5, end: i * 0.5 + 0.4} end)
  end

  defp cost(%{modality: :image}), do: Cost.new(:images, 1)

  defp cost(%{modality: :speech} = request),
    do: Cost.new(:characters, String.length(request[:prompt] || ""))

  defp cost(request), do: Cost.new(:seconds, request[:seconds] || 5)

  defp encode(result) do
    Map.update(result, :cost, nil, &encode_cost/1)
  end

  defp encode_cost(nil), do: nil

  defp encode_cost(%Cost{unit: unit, count: count}),
    do: %{"unit" => Atom.to_string(unit), "count" => count}

  defp decode(%{} = result) do
    %{
      media_type: result["media_type"],
      size: result["size"],
      cost: decode_cost(result["cost"])
    }
    |> Map.merge(if words = result["words"], do: %{words: decode_words(words)}, else: %{})
  end

  defp decode_cost(%{"unit" => unit, "count" => count}),
    do: Cost.new(String.to_existing_atom(unit), count)

  defp decode_cost(_none), do: nil

  defp decode_words(words),
    do: Enum.map(words, &%{word: &1["word"], start: &1["start"], end: &1["end"]})

  defp chunk(0), do: nil

  defp chunk(left) do
    n = min(left, @chunk)
    {:binary.copy(<<0>>, n), left - n}
  end

  defp sign(body, secret),
    do: :crypto.mac(:hmac, :sha256, secret, body) |> Base.encode16(case: :lower)

  defp get(ref), do: Agent.get(server(), &Map.get(&1, ref))

  defp put(ref, fields),
    do: Agent.update(server(), &Map.update(&1, ref, fields, fn job -> Map.merge(job, fields) end))

  defp server do
    case Agent.start(fn -> %{} end, name: __MODULE__) do
      {:ok, pid} -> pid
      {:error, {:already_started, pid}} -> pid
    end
  end
end
