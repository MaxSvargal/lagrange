if Code.ensure_loaded?(Ecto) do
  defmodule VisitorSignIn.Store.Ecto do
    @moduledoc """
    A `VisitorSignIn.Store` in an application's database (`accounts/FR-098`),
    as `{VisitorSignIn.Store.Ecto, MyApp.Repo}`, on the table
    `VisitorSignIn.Store.Ecto.Migration` creates. Spending and claiming are
    one conditional statement each, so two requests spend an entry once.
    """
    @behaviour VisitorSignIn.Store

    import Ecto.Query

    defmodule Entry do
      @moduledoc "One stored entry."
      use Ecto.Schema

      @primary_key false
      schema "visitor_sign_in_entries" do
        field(:kind, :string, primary_key: true)
        field(:key, :string, primary_key: true)
        field(:value, :binary)
        field(:subject, :string)
        field(:expires_at, :integer)
        field(:used_at, :integer)
      end
    end

    @impl true
    def put(repo, kind, key, value, subject, expires_at) do
      row = row(kind, key, value, subject, expires_at, nil)

      repo.insert_all(Entry, [row],
        on_conflict: {:replace, [:value, :subject, :expires_at, :used_at]},
        conflict_target: [:kind, :key]
      )

      :ok
    end

    @impl true
    def peek(repo, kind, key, now) do
      case repo.one(from(e in Entry, where: e.kind == ^to_string(kind) and e.key == ^key)) do
        nil -> {:error, :invalid}
        %Entry{used_at: used} when not is_nil(used) -> {:error, :replayed}
        %Entry{expires_at: at} when at <= now -> {:error, :expired}
        %Entry{value: value} -> {:ok, :erlang.binary_to_term(value, [:safe])}
      end
    end

    @impl true
    def spend(repo, kind, key, now) do
      query =
        from(e in Entry,
          where:
            e.kind == ^to_string(kind) and e.key == ^key and is_nil(e.used_at) and
              e.expires_at > ^now,
          select: e.value
        )

      case repo.update_all(query, set: [used_at: now]) do
        {1, [value]} -> {:ok, :erlang.binary_to_term(value, [:safe])}
        {0, _none} -> peek(repo, kind, key, now)
      end
    end

    @impl true
    def claim(repo, kind, key, expires_at) do
      case repo.insert_all(Entry, [row(kind, key, true, nil, expires_at, expires_at)],
             on_conflict: :nothing,
             conflict_target: [:kind, :key]
           ) do
        {1, _} -> :ok
        {0, _} -> {:error, :replayed}
      end
    end

    @impl true
    def touch(repo, kind, key, expires_at) do
      repo.update_all(from(e in Entry, where: e.kind == ^to_string(kind) and e.key == ^key),
        set: [expires_at: expires_at]
      )

      :ok
    end

    @impl true
    def hit(repo, kind, key, now, window) do
      kind = "#{kind}:hit"
      id = Base.url_encode64(:crypto.strong_rand_bytes(12), padding: false)
      repo.insert_all(Entry, [row(kind, id, true, key, now + window, nil)])
      repo.delete_all(from(e in Entry, where: e.kind == ^kind and e.expires_at <= ^now))

      repo.aggregate(
        from(e in Entry, where: e.kind == ^kind and e.subject == ^key and e.expires_at > ^now),
        :count
      )
    end

    @impl true
    def drop_subject(repo, kind, subject) do
      now = System.system_time(:second)

      repo.update_all(
        from(e in Entry,
          where: e.kind == ^to_string(kind) and e.subject == ^subject and is_nil(e.used_at)
        ),
        set: [used_at: now]
      )

      :ok
    end

    defp row(kind, key, value, subject, expires_at, used_at) do
      %{
        kind: to_string(kind),
        key: key,
        value: :erlang.term_to_binary(value),
        subject: subject,
        expires_at: expires_at,
        used_at: used_at
      }
    end
  end
end

if Code.ensure_loaded?(Ecto.Migration.Runner) do
  defmodule VisitorSignIn.Store.Ecto.Migration do
    @moduledoc """
    The table of `VisitorSignIn.Store.Ecto` (`accounts/FR-098`); call
    `up/0` and `down/0` from an application's migration.
    """
    use Ecto.Migration

    def up do
      create table(:visitor_sign_in_entries, primary_key: false) do
        add(:kind, :string, primary_key: true)
        add(:key, :string, primary_key: true)
        add(:value, :binary, null: false)
        add(:subject, :string)
        add(:expires_at, :bigint, null: false)
        add(:used_at, :bigint)
      end

      create(index(:visitor_sign_in_entries, [:kind, :subject]))
    end

    def down, do: drop(table(:visitor_sign_in_entries))
  end
end
