defmodule Lagrange.Repo.Migrations.DropOldEngineColumns do
  @moduledoc """
  Drops the stage's account and product columns and the run and message
  columns whose facts moved (`agents/FR-546`), once
  `Lagrange.Engine.RunFactsMove.unmoved/1` names none.
  """

  use Ecto.Migration

  Module.register_attribute(__MODULE__, :contraction, persist: true)
  Module.register_attribute(__MODULE__, :moves, persist: true)
  @contraction true
  @moves [Lagrange.Engine.RunFactsMove]

  @stage [
    {:output, :map},
    {:plan, :map},
    {:self_check_detail, :map},
    {:size, :map},
    {:input_tokens, :bigint},
    {:output_tokens, :bigint},
    {:cache_read_tokens, :bigint},
    {:cache_write_tokens, :bigint},
    {:cost_usd, :decimal},
    {:turns, :bigint},
    {:tool_calls, :bigint},
    {:duration_ms, :bigint},
    {:unreported, :boolean},
    {:account_sessions, :map}
  ]
  @run [
    {:environment_id, :uuid},
    {:start_commit_sha, :text},
    {:migrations_before, {:array, :bigint}},
    {:restore, :map},
    {:released_at, :utc_datetime_usec},
    {:release_attempts, :bigint},
    {:release_retry_at, :utc_datetime_usec},
    {:release_failure, :text}
  ]
  @message [{:variant_id, :uuid}, {:environment_id, :uuid}]

  def up do
    case unmoved() do
      left when left == %{} ->
        :ok

      left ->
        raise "columns still hold values with no new home: " <>
                Enum.map_join(left, ", ", fn {column, count} -> "#{column} (#{count})" end) <>
                "; run Axonn.Release.move_run_facts/0 first (agents/FR-546)"
    end

    drop_if_exists(
      index(:engine_runs, [:environment_id], name: "engine_runs_one_active_per_environment")
    )

    alter table(:engine_stages) do
      for {column, type} <- @stage, do: remove_if_exists(column, type)
    end

    alter table(:engine_runs) do
      for {column, type} <- @run, do: remove_if_exists(column, type)
    end

    alter table(:engine_messages) do
      for {column, type} <- @message, do: remove_if_exists(column, type)
    end
  end

  defp unmoved do
    if Code.ensure_loaded?(Lagrange.Engine.RunFactsMove),
      do: apply(Lagrange.Engine.RunFactsMove, :unmoved, [repo()]),
      else: %{}
  end

  def down do
    alter table(:engine_messages) do
      add(:variant_id, :uuid)
      add(:environment_id, :uuid)
    end

    alter table(:engine_runs) do
      add(:environment_id, :uuid)
      add(:start_commit_sha, :text)
      add(:migrations_before, {:array, :bigint})
      add(:restore, :map)
      add(:released_at, :utc_datetime_usec)
      add(:release_attempts, :bigint, null: false, default: 0)
      add(:release_retry_at, :utc_datetime_usec)
      add(:release_failure, :text)
    end

    alter table(:engine_stages) do
      for {column, type} <- @stage, do: add(column, type)
    end

    create(
      index(:engine_runs, [:environment_id],
        name: "engine_runs_one_active_per_environment",
        unique: true,
        where: "state IN ('running', 'awaiting_input')"
      )
    )
  end
end
