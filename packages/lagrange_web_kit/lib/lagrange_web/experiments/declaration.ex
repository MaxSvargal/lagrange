defmodule LagrangeWeb.Experiments.Declaration do
  @moduledoc """
  One experiment or flag a product declares (`web-shell/FR-1950`):

      use LagrangeWeb.Experiments.Declaration,
        key: :front_door,
        version: 1,
        variants: [landing: 5000, classic: 5000],
        control: :landing,
        goals: [:brief, :signed_up]

  A flag takes `flag: true, rollout: 2000` in place of `variants:` and
  `control:`: variants `off: 8000, on: 2000`, control `off`. The product lists
  its modules under `config :lagrange_web_kit, LagrangeWeb.Experiments,
  declarations: [...]`; the boot checks them.
  """
  @moduledoc tier: :public

  @type t :: %{
          module: module(),
          key: atom(),
          version: pos_integer(),
          variants: [{atom(), integer()}],
          control: atom(),
          goals: [atom()],
          flag: boolean()
        }

  @doc "The declaration as data."
  @callback experiment() :: t()

  defmacro __using__(opts) do
    quote bind_quoted: [opts: opts] do
      @behaviour LagrangeWeb.Experiments.Declaration
      @lagrange_experiment LagrangeWeb.Experiments.Declaration.build(__MODULE__, opts)

      @impl LagrangeWeb.Experiments.Declaration
      def experiment, do: @lagrange_experiment
    end
  end

  @doc false
  @spec build(module(), keyword()) :: t()
  def build(module, opts) do
    opts =
      Keyword.validate!(opts, [
        :key,
        :variants,
        :control,
        :rollout,
        version: 1,
        goals: [],
        flag: false
      ])

    {variants, control} =
      if opts[:flag] do
        rollout = Keyword.fetch!(opts, :rollout)
        {[off: 10_000 - rollout, on: rollout], :off}
      else
        {Keyword.fetch!(opts, :variants), Keyword.fetch!(opts, :control)}
      end

    %{
      module: module,
      key: Keyword.fetch!(opts, :key),
      version: opts[:version],
      variants: variants,
      control: control,
      goals: opts[:goals],
      flag: opts[:flag]
    }
  end
end
