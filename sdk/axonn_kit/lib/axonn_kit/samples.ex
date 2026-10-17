defmodule AxonnKit.Samples do
  @moduledoc """
  Writes `test/support/samples.exs` once: the `<App>Web.Samples` module the
  generated tests seed rows with, filling every attribute a row cannot be
  saved without.
  """

  @path "test/support/samples.exs"

  def path, do: @path

  if Code.ensure_loaded?(Igniter) do
    def ensure(igniter), do: AxonnKit.create_once(igniter, @path, source(AxonnKit.web(igniter)))
  end

  @doc "The samples module of the web module `web`."
  def source(web) do
    """
    defmodule #{inspect(Module.concat(web, Samples))} do
      @moduledoc "Rows for tests: every attribute a row needs, then the test's own values."

      def seed!(resource, attrs) do
        Ash.Seed.seed!(resource, Map.merge(required(resource), attrs))
      end

      def required(resource) do
        for attribute <- Ash.Resource.Info.public_attributes(resource),
            required?(resource, attribute.name),
            into: %{},
            do: {attribute.name, sample(attribute)}
      end

      def required?(resource, name) do
        case Ash.Resource.Info.attribute(resource, name) do
          %{allow_nil?: false, default: nil, generated?: false, primary_key?: false} -> true
          _optional -> false
        end
      end

      def form_value(resource, name) do
        resource |> Ash.Resource.Info.attribute(name) |> sample() |> to_string()
      end

      def sample(%{type: Ash.Type.Atom, constraints: constraints}),
        do: hd(constraints[:one_of] || [:sample])

      def sample(%{type: type}), do: value(type)

      def value(Ash.Type.Integer), do: 1
      def value(Ash.Type.Float), do: 1.5
      def value(Ash.Type.Decimal), do: Decimal.new("1.5")
      def value(Ash.Type.Boolean), do: true
      def value(Ash.Type.Date), do: ~D[2026-01-01]
      def value(Ash.Type.UtcDatetime), do: ~U[2026-01-01 00:00:00Z]
      def value(Ash.Type.UtcDatetimeUsec), do: ~U[2026-01-01 00:00:00.000000Z]
      def value(_text), do: "Sample"
    end
    """
  end
end
