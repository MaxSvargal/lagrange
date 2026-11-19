defmodule Lagrange.Product.Transformers.DefaultChannels do
  @moduledoc """
  Sets each subject's `default_channels` from its `default:` (`accounts/FR-092`):
  `true` is `[:email]`, `false` is `[]`, a list is itself.
  """
  @moduledoc tier: :internal
  use Spark.Dsl.Transformer

  alias Lagrange.Product.Subject
  alias Spark.Dsl.Transformer

  @impl Spark.Dsl.Transformer
  def transform(dsl) do
    dsl =
      for %Subject{} = subject <- Transformer.get_entities(dsl, [:notifications]),
          reduce: dsl do
        dsl ->
          Transformer.replace_entity(
            dsl,
            [:notifications],
            %{subject | default_channels: channels(subject.default)},
            &(match?(%Subject{}, &1) and &1.name == subject.name)
          )
      end

    {:ok, dsl}
  end

  defp channels(true), do: [:email]
  defp channels(false), do: []
  defp channels(channels) when is_list(channels), do: Enum.uniq(channels)
end
