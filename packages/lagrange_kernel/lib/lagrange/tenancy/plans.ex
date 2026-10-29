defmodule Lagrange.Tenancy.Plans do
  @moduledoc """
  The plans the platform sells, in order (`billing/FR-008`, `tenancy/FR-012`):
  the one list every plan attribute, page and seed reads.
  """

  @keys [:free, :pro, :business, :enterprise]
  @labels %{free: "Free", pro: "Pro", business: "Business", enterprise: "Enterprise"}
  @tokens_per_credit 50_000

  @credits_file Path.expand("../../../priv/tenancy/credits.yaml", __DIR__)
  @external_resource @credits_file
  @usd_per_credit @credits_file
                  |> YamlElixir.read_from_file!()
                  |> Map.fetch!("usd_per_credit")
                  |> to_string()

  @type key :: :free | :pro | :business | :enterprise

  @spec keys() :: [key()]
  def keys, do: @keys

  @doc "Whether an account on `plan` pays; anything but a sold paid plan does not."
  @spec paid?(atom() | String.t() | nil) :: boolean()
  def paid?(plan), do: cast(plan) not in [nil, :free]

  @spec label(atom() | String.t()) :: String.t()
  def label(plan) when plan in @keys, do: Map.fetch!(@labels, plan)
  def label(plan) when is_binary(plan), do: if(key = cast(plan), do: label(key), else: plan)

  @doc "The sold plan named `name`, or nil."
  @spec cast(atom() | String.t() | nil) :: key() | nil
  def cast(plan) when plan in @keys, do: plan
  def cast(name) when is_binary(name), do: Enum.find(@keys, &(Atom.to_string(&1) == name))
  def cast(_other), do: nil

  @doc "Metered tokens in one credit, the unit an allowance is shown in."
  @spec tokens_per_credit() :: pos_integer()
  def tokens_per_credit, do: @tokens_per_credit

  @doc "What one credit is worth in US dollars, from `priv/tenancy/credits.yaml`."
  @spec usd_per_credit() :: Decimal.t()
  def usd_per_credit, do: Decimal.new(@usd_per_credit)

  @spec credits(non_neg_integer()) :: non_neg_integer()
  def credits(tokens) when is_integer(tokens), do: div(tokens, @tokens_per_credit)
end
