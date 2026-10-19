defmodule Axonn.TestKit.Tiers do
  @moduledoc """
  The tier registry (`testing/FR-031`): the generic tiers in `tiers.exs`
  beside this file and a product's in its `ops/tiers.exs`. A tier is on when
  its `switch:` variable is `1` or `true`, or its `probe:` answers true.
  `lane:` is `nil`, `:own`, `{:gate, suites}`, `{:live, suites}` or
  `{:script, path}`; a `:live` tier runs only through `mix test.live`.
  """

  defmodule Tier do
    @moduledoc "One declared tier."
    defstruct [
      :tag,
      :needs,
      :turned_on,
      :runs_in,
      :switch,
      :probe,
      :lane,
      :lane_os,
      lane_env: []
    ]

    @type t :: %__MODULE__{}
  end

  @generic Path.expand("tiers.exs", __DIR__)
  @product Path.expand("../../../../../ops/tiers.exs", __DIR__)

  @doc "Every declared tier: the generic ones, then the product's."
  @spec all() :: [Tier.t()]
  def all, do: read(@generic) ++ read(@product)

  @doc "The declared tags."
  @spec tags() :: [atom()]
  def tags, do: Enum.map(all(), & &1.tag)

  @doc "The tiers in the data file at `path`, or none when it is absent."
  @spec read(Path.t()) :: [Tier.t()]
  def read(path) do
    if File.regular?(path) do
      {entries, _binding} = Code.eval_file(path)
      Enum.map(entries, &struct!(Tier, &1))
    else
      []
    end
  end

  @doc "Whether `tier` is on under `env`, a probe in `probes` replacing its own."
  @spec on?(Tier.t(), map(), map()) :: boolean()
  def on?(%Tier{} = tier, env, probes \\ %{}) do
    cond do
      probe = probes[tier.tag] -> probe.(env) == true
      tier.switch -> env[tier.switch] in ["1", "true"]
      tier.probe -> tier.probe.(env) == true
      true -> false
    end
  end
end
