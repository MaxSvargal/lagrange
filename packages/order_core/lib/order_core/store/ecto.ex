if Code.ensure_loaded?(Ecto.Adapters.SQL) do
  defmodule OrderCore.Store.Ecto do
    @moduledoc """
    A store in an application's PostgreSQL database, through its Ecto repo:
    one table, `order_core_entries`, that `OrderCore.Migration` creates. A
    lock is the key's row taken `FOR UPDATE`.

        store = OrderCore.Store.Ecto.new(MyApp.Repo)
    """

    @behaviour OrderCore.Store

    alias OrderCore.Store

    @spec new(module()) :: Store.t()
    def new(repo), do: %Store{module: __MODULE__, ref: repo}

    @impl Store
    def transaction(repo, fun) do
      repo.transaction(fn ->
        case fun.(%Store{module: __MODULE__, ref: repo}) do
          {:ok, value} -> value
          {:error, reason} -> repo.rollback(reason)
        end
      end)
    end

    @impl Store
    def lock(%Store{ref: repo}, {kind, id}) do
      repo.query!(
        "INSERT INTO order_core_entries (kind, id) VALUES ($1, $2) ON CONFLICT DO NOTHING",
        [to_string(kind), encode(id)]
      )

      repo.query!(
        "SELECT 1 FROM order_core_entries WHERE kind = $1 AND id = $2 FOR UPDATE",
        [to_string(kind), encode(id)]
      )

      :ok
    end

    @impl Store
    def get(%Store{ref: repo}, {kind, id}) do
      case repo.query!(
             "SELECT value FROM order_core_entries WHERE kind = $1 AND id = $2",
             [to_string(kind), encode(id)]
           ) do
        %{rows: [[value]]} -> value(value)
        %{rows: []} -> nil
      end
    end

    @impl Store
    def put(%Store{ref: repo}, {kind, id}, value) do
      repo.query!(
        "INSERT INTO order_core_entries (kind, id, value) VALUES ($1, $2, $3) " <>
          "ON CONFLICT (kind, id) DO UPDATE SET value = EXCLUDED.value",
        [to_string(kind), encode(id), value && :erlang.term_to_binary(value)]
      )

      :ok
    end

    @impl Store
    def list(%Store{ref: repo}, kind) do
      %{rows: rows} =
        repo.query!(
          "SELECT id, value FROM order_core_entries WHERE kind = $1 AND value IS NOT NULL",
          [to_string(kind)]
        )

      for [id, value] <- rows,
          do:
            {{kind, id |> Base.url_decode64!() |> :erlang.binary_to_term([:safe])}, value(value)}
    end

    defp encode(id), do: id |> :erlang.term_to_binary([:deterministic]) |> Base.url_encode64()

    defp value(nil), do: nil
    defp value(binary), do: :erlang.binary_to_term(binary, [:safe])
  end

  defmodule OrderCore.Migration do
    @moduledoc """
    The table `OrderCore.Store.Ecto` keeps; call from a migration:

        def up, do: OrderCore.Migration.up()
        def down, do: OrderCore.Migration.down()
    """

    use Ecto.Migration

    def up do
      create table(:order_core_entries, primary_key: false) do
        add(:kind, :text, primary_key: true)
        add(:id, :text, primary_key: true)
        add(:value, :binary)
      end
    end

    def down, do: drop(table(:order_core_entries))
  end
end
