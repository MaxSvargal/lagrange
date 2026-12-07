defmodule OrderCore.SourcesTest.Stock do
  use OrderCore.SourceCase, source: OrderCore.Sources.Stock

  def put(store, ref),
    do:
      OrderCore.Sources.Stock.put(store, ref, %{
        amount: 900,
        currency: "USD",
        title: "Candle",
        count: 1
      })
end

defmodule OrderCore.SourcesTest.Hold do
  use OrderCore.SourceCase, source: OrderCore.Sources.Hold

  def put(store, ref),
    do: OrderCore.Sources.Hold.put(store, ref, %{amount: 5000, currency: "USD", title: "10:00"})
end

defmodule OrderCore.SourcesTest.Seat do
  use OrderCore.SourceCase, source: OrderCore.Sources.Seat

  def put(store, ref),
    do:
      OrderCore.Sources.Seat.put(store, ref, %{
        amount: 2000,
        currency: "USD",
        title: "Yoga",
        capacity: 1
      })
end

defmodule OrderCore.SourcesTest.EctoStock do
  use OrderCore.SourceCase, source: OrderCore.Sources.Stock, tags: [:postgres]

  def store do
    OrderCore.TestRepo.query!("DELETE FROM order_core_entries")
    OrderCore.Store.Ecto.new(OrderCore.TestRepo)
  end

  def put(store, ref),
    do:
      OrderCore.Sources.Stock.put(store, ref, %{
        amount: 900,
        currency: "USD",
        title: "Candle",
        count: 1
      })
end
