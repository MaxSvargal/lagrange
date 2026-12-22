defmodule Lagrange.ModelAccess.Catalog do
  @moduledoc """
  The models the platform may bind a tier to (`model-access/FR-028`): the
  Claude models, and the OpenAI models the Codex CLI serves under a ChatGPT
  sign-in. Adding a model is a reviewed change to `@listed`; a Claude
  model's efforts and prices come from `Lagrange.Models` (`model-access/FR-083`).

  For each model it records:

    * `providers` -- the model's full id at each provider that carries it;
    * `kind` -- the harness that runs it, `:claude_cli` or `:codex_cli`;
    * `efforts` -- the effort levels it accepts, a subset of `efforts/0`;
    * `tools?` -- whether it supports tool use. A model that does not can
      never run a stage, every one of which calls tools;
    * `usd_per_mtok` -- its list price per million input and output tokens,
      which prices each call the `:api` kind makes (`model-access/FR-050`);
      absent on a model the catalog does not price;
    * `fast_usd_per_mtok` -- present only on a model that offers fast output
      on the Anthropic API, its price there (`model-access/FR-077`).

  The OpenAI-compatible adapter's model (`model-access/FR-065`) is held
  apart from these: no tier binds to it, it does not support tool use and
  the catalog does not price it. Only `candidates/1` offers it.

  Tiers are ordered `fast < balanced < reasoning` and efforts by `efforts/0`;
  the resolver's plan caps clamp by these two orders (`model-access/FR-029`).
  """

  require Logger

  alias Lagrange.ModelAccess.Providers

  @efforts ~w(low medium high xhigh max)
  @tiers [:fast, :balanced, :reasoning]
  @providers [:anthropic, :bedrock, :vertex, :openai]
  @adapter_model "openai-compatible"

  @listed %{
    "claude-opus-5-6" => %{
      providers: %{
        anthropic: "claude-opus-5-6",
        bedrock: "global.anthropic.claude-opus-5-6",
        vertex: "claude-opus-5-6"
      },
      kind: :claude_cli,
      tools?: true
    },
    "claude-sonnet-5-6" => %{
      providers: %{
        anthropic: "claude-sonnet-5-6",
        bedrock: "global.anthropic.claude-sonnet-5-6",
        vertex: "claude-sonnet-5-6"
      },
      kind: :claude_cli,
      tools?: true
    },
    "claude-opus-5-5" => %{
      providers: %{
        anthropic: "claude-opus-5-5",
        bedrock: "anthropic.claude-opus-5-5-v1:0",
        vertex: "claude-opus-5-5"
      },
      kind: :claude_cli,
      tools?: true
    },
    "claude-sonnet-5-5" => %{
      providers: %{
        anthropic: "claude-sonnet-5-5",
        bedrock: "anthropic.claude-sonnet-5-5-v1:0",
        vertex: "claude-sonnet-5-5"
      },
      kind: :claude_cli,
      tools?: true
    },
    "claude-sonnet-5" => %{
      providers: %{
        anthropic: "claude-sonnet-5",
        bedrock: "anthropic.claude-sonnet-5-v1:0",
        vertex: "claude-sonnet-5"
      },
      kind: :claude_cli,
      tools?: true
    },
    "claude-haiku-4-5-20251001" => %{
      providers: %{
        anthropic: "claude-haiku-4-5-20251001",
        bedrock: "anthropic.claude-haiku-4-5-20251001-v1:0",
        vertex: "claude-haiku-4-5@20251001"
      },
      kind: :claude_cli,
      tools?: true
    },
    "gpt-6-sol" => %{
      providers: %{openai: "gpt-6-sol"},
      kind: :codex_cli,
      efforts: ~w(low medium high xhigh),
      tools?: true
    },
    "gpt-6-luna" => %{
      providers: %{openai: "gpt-6-luna"},
      kind: :codex_cli,
      efforts: ~w(low medium high xhigh),
      tools?: true
    },
    "gpt-5.5" => %{
      providers: %{openai: "gpt-5.5"},
      kind: :codex_cli,
      efforts: ~w(low medium high xhigh),
      tools?: true
    },
    "gpt-5.2-codex" => %{
      providers: %{openai: "gpt-5.2-codex"},
      kind: :codex_cli,
      efforts: ~w(low medium high xhigh),
      tools?: true
    }
  }

  @models Map.new(@listed, fn {id, entry} ->
            case Lagrange.Models.row(id) do
              :unknown ->
                {id, entry}

              row ->
                rates = Map.take(row.prices, [:input, :output])
                figures = %{efforts: row.efforts, usd_per_mtok: rates}

                figures =
                  if row[:fast], do: Map.put(figures, :fast_usd_per_mtok, row.fast), else: figures

                {id, Map.merge(entry, figures)}
            end
          end)

  @adapter_models %{
    @adapter_model => %{
      providers: %{openai_compatible: @adapter_model},
      efforts: [],
      tools?: false
    }
  }

  # ⚠️ `--tools default` is not one of them: it survives only as a role's
  # shipped default (`model-access/FR-027`).
  @builtin_tools ~w(Agent Bash Edit Glob Grep LS MultiEdit NotebookEdit NotebookRead Read
                    Task TodoWrite WebFetch WebSearch Write)

  @type model :: String.t()
  @type provider :: :anthropic | :bedrock | :vertex | :openai
  @type kind :: :claude_cli | :codex_cli
  @type tier :: :fast | :balanced | :reasoning
  @type refusal ::
          :unknown_model
          | :provider_does_not_carry
          | :no_tools
          | :provider_not_configured
          | {:fallback_same_kind, kind()}

  @max_tokens_per_turn 64_000
  @usd_per_mtok %{fast: 5, balanced: 15, reasoning: 25}

  @doc "The most tokens one turn of a `tier` model may produce (`agents/FR-424`)."
  @spec max_tokens_per_turn(tier()) :: pos_integer()
  def max_tokens_per_turn(tier) when tier in @tiers, do: @max_tokens_per_turn

  @doc "The price of one token on `tier`, in USD, priced at its dearest model."
  @spec usd_per_token(tier()) :: Decimal.t()
  def usd_per_token(tier) when tier in @tiers,
    do: Decimal.div(Decimal.new(Map.fetch!(@usd_per_mtok, tier)), 1_000_000)

  # The dearest input and output prices in the catalog: what a call to a
  # model it does not price costs when the deployment sets no price
  # (`model-access/FR-070`).
  @priced for %{usd_per_mtok: rates} <- Map.values(@models), do: rates
  @highest_usd_per_mtok %{
    input: @priced |> Enum.map(& &1.input) |> Enum.max(),
    output: @priced |> Enum.map(& &1.output) |> Enum.max()
  }

  @doc """
  The price in USD of one call to `model` that consumed `usage`: `{:ok,
  price}` at the catalog's list price, or at the deployment's
  `OPENAI_COMPATIBLE_USD_PER_MTOK` for a model the catalog does not price,
  and `{:estimated, price}` at the catalog's highest input and output prices
  when the deployment sets none (`model-access/FR-070`). Cache reads cost a
  tenth of an input token and cache writes a quarter more. `fast: true`
  prices a call that ran with fast output at the model's fast rates. The
  rates are the `Lagrange.Models` row's; `:table` replaces its rows (tests).
  """
  @spec price(model(), map(), keyword()) :: {:ok | :estimated, Decimal.t()}
  def price(model, usage, opts \\ []) do
    fast = Keyword.get(opts, :fast) == true
    table = Keyword.get(opts, :table, Lagrange.Models.rows())

    listed =
      Enum.find_value(@listed, fn {id, entry} ->
        if model in [id | Map.values(entry.providers)], do: id
      end)

    case if(listed, do: Lagrange.Models.row(listed, table), else: :unknown) do
      %{fast: rates} when fast ->
        {:ok, priced(usage, rates)}

      %{prices: rates} ->
        {:ok, priced(usage, rates)}

      :unknown ->
        case Lagrange.ModelAccess.Config.unpriced_usd_per_mtok() do
          nil -> {:estimated, priced(usage, @highest_usd_per_mtok)}
          rates -> {:ok, priced(usage, rates)}
        end
    end
  end

  @estimated [:lagrange, :model_access, :price, :estimated]

  @doc "Every telemetry event this module emits."
  @spec events() :: [[atom()]]
  def events, do: [@estimated]

  @doc """
  Tells that a call to `model` was priced by estimate at `price`
  (`model-access/FR-072`): emits `[:lagrange, :model_access, :price, :estimated]`
  every time and logs a warning the first time this node sees `model`.
  """
  @spec told_estimate(%{model: model(), price: Decimal.t()}) :: :ok
  def told_estimate(%{model: model, price: price}) do
    :telemetry.execute(@estimated, %{usd: Decimal.to_float(price)}, %{model: model})

    key = {__MODULE__, :told_estimate, model}

    unless :persistent_term.get(key, false) do
      :persistent_term.put(key, true)

      Logger.warning(
        "#{model} is not in the model catalog and OPENAI_COMPATIBLE_USD_PER_MTOK is not set: " <>
          "its calls are priced at the catalog's highest rates; set the variable to " <>
          "\"<input>,<output>\" USD per million tokens to price them"
      )
    end

    :ok
  end

  defp priced(usage, %{input: input, output: output}) do
    [
      {usage[:input_tokens], input, "1"},
      {usage[:output_tokens], output, "1"},
      {usage[:cache_read_input_tokens], input, "0.1"},
      {usage[:cache_creation_input_tokens], input, "1.25"}
    ]
    |> Enum.reduce(Decimal.new(0), fn {tokens, rate, factor}, total ->
      tokens = Decimal.mult(Decimal.new(tokens || 0), Decimal.new(rate))
      Decimal.add(total, Decimal.mult(tokens, Decimal.new(factor)))
    end)
    |> Decimal.div(1_000_000)
  end

  @doc "Every model the catalog holds, by its canonical id."
  @spec models() :: %{model() => map()}
  def models, do: @models

  @doc "The effort levels, lowest first."
  @spec efforts() :: [String.t()]
  def efforts, do: @efforts

  @doc "The tiers, lowest first."
  @spec tiers() :: [tier()]
  def tiers, do: @tiers

  @doc "The providers a tier may be bound on."
  @spec providers() :: [provider()]
  def providers, do: @providers

  @doc "The built-in tools a profile may allow."
  @spec builtin_tools() :: [String.t()]
  def builtin_tools, do: @builtin_tools

  @doc "One model's entry, or `:error`. `:models` replaces the catalog (tests)."
  @spec fetch(model(), keyword()) :: {:ok, map()} | :error
  def fetch(model, opts \\ []), do: Map.fetch(Keyword.get(opts, :models, @models), model)

  @doc """
  Whether `model` on `provider` can run a stage: `:ok`, or the first reason
  it cannot, in the order the spec lists them.

  Options: `:fallback` is a `{model, provider}` fallback binding, refused
  when it runs on the same harness kind as `model`; `:models` replaces the
  catalog (tests), `:configured?` replaces `Providers.configured?/1`.
  """
  @spec check(model(), provider(), keyword()) :: :ok | {:error, refusal()}
  def check(model, provider, opts \\ []) do
    configured? = Keyword.get(opts, :configured?, &Providers.configured?/1)

    with {:ok, entry} <- fetch_or(model, opts),
         :ok <- carried(entry, provider),
         :ok <- tools(entry),
         :ok <- if(configured?.(provider), do: :ok, else: {:error, :provider_not_configured}) do
      fallback(entry, Keyword.get(opts, :fallback), opts)
    end
  end

  defp fallback(_entry, nil, _opts), do: :ok

  defp fallback(%{kind: kind}, {model, provider}, opts) do
    with :ok <- check(model, provider, Keyword.delete(opts, :fallback)),
         {:ok, %{kind: ^kind}} <- fetch(model, opts) do
      {:error, {:fallback_same_kind, kind}}
    else
      {:ok, _other_kind} -> :ok
      refused -> refused
    end
  end

  defp fetch_or(model, opts) do
    case fetch(model, opts) do
      {:ok, entry} -> {:ok, entry}
      :error -> {:error, :unknown_model}
    end
  end

  defp carried(%{providers: providers}, provider) do
    if Map.has_key?(providers, provider), do: :ok, else: {:error, :provider_does_not_carry}
  end

  defp tools(%{tools?: true}), do: :ok
  defp tools(_entry), do: {:error, :no_tools}

  @doc false
  @spec candidates(map() | nil) :: [map()]
  def candidates(binding) do
    (own(binding) ++ adapter())
    |> Enum.flat_map(fn candidate ->
      case Providers.jurisdiction(candidate.provider) do
        {:ok, jurisdiction} ->
          [Map.merge(candidate, %{jurisdiction: jurisdiction, tools?: tools?(candidate.model)})]

        {:error, _unknown} ->
          []
      end
    end)
  end

  defp own(nil), do: []

  defp own(%{model: model, provider: provider} = binding) do
    others =
      for other <- @providers,
          other != provider,
          provider_id(model, other) != nil,
          Providers.configured?(other),
          do: %{binding | provider: other} |> Map.put(:backend, :delegated_cli)

    [binding | others]
  end

  defp adapter do
    if Providers.configured?(:openai_compatible),
      do: [%{model: @adapter_model, provider: :openai_compatible, backend: :api}],
      else: []
  end

  defp tools?(model) do
    case Map.fetch(Map.merge(@models, @adapter_models), model) do
      {:ok, %{tools?: tools?}} -> tools?
      :error -> false
    end
  end

  @doc "Every id a provider knows a catalog model by, each one pinned."
  @spec provider_ids() :: [String.t()]
  def provider_ids,
    do: @models |> Map.values() |> Enum.flat_map(&Map.values(&1.providers)) |> Enum.uniq()

  @doc "The id `provider` knows `model` by, or `nil` when it does not carry it."
  @spec provider_id(model(), provider()) :: String.t() | nil
  def provider_id(model, provider) do
    case fetch(model) do
      {:ok, %{providers: providers}} -> Map.get(providers, provider)
      :error -> nil
    end
  end

  @doc """
  Whether a launch of `model` on `provider` may ask for fast output: only
  on the Anthropic API, and only for a model with fast rates.
  """
  @spec fast?(model() | nil, provider() | nil) :: boolean()
  def fast?(model, provider) when provider in [nil, :anthropic] do
    match?({:ok, %{fast_usd_per_mtok: _}}, fetch(to_string(model)))
  end

  def fast?(_model, _provider), do: false

  @doc "Whether `model` accepts `effort`. An unknown model accepts nothing."
  @spec accepts_effort?(model(), String.t()) :: boolean()
  def accepts_effort?(model, effort) do
    case fetch(model) do
      {:ok, %{efforts: efforts}} -> to_string(effort) in efforts
      :error -> false
    end
  end

  @doc "The rank of an effort, `nil` for one the catalog does not know."
  @spec effort_rank(String.t() | nil) :: non_neg_integer() | nil
  def effort_rank(nil), do: nil
  def effort_rank(effort), do: Enum.find_index(@efforts, &(&1 == to_string(effort)))

  @doc "The rank of a tier, `nil` for one the catalog does not know."
  @spec tier_rank(tier() | nil) :: non_neg_integer() | nil
  def tier_rank(nil), do: nil
  def tier_rank(tier), do: Enum.find_index(@tiers, &(&1 == tier))

  @doc "A tier from its string or atom form, or `nil`."
  @spec tier(String.t() | atom() | nil) :: tier() | nil
  def tier(tier) when tier in @tiers, do: tier
  def tier(name) when is_binary(name), do: Enum.find(@tiers, &(Atom.to_string(&1) == name))
  def tier(_other), do: nil

  @doc "A provider from its string or atom form, or `nil`."
  @spec provider(String.t() | atom() | nil) :: provider() | nil
  def provider(provider) when provider in @providers, do: provider

  def provider(name) when is_binary(name),
    do: Enum.find(@providers, &(Atom.to_string(&1) == name))

  def provider(_other), do: nil
end
