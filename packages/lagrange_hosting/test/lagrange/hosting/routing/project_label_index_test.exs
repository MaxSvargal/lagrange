defmodule Lagrange.Hosting.Routing.ProjectLabelIndexTest do
  @moduledoc """
  The label namespace is enforced by the database (`routing/FR-040`,
  `routing/FR-041`).

  ⚠️ Every insert here is raw SQL: the *index* must refuse the second write, as
  the only thing between two allocation walks that picked the same candidate at
  the same moment.

  `Ash.create/2` would grade the resource's own validations, which two
  concurrent callers both pass.

  Each attempt runs inside its own `Repo.transaction/1`, which is a savepoint
  under the test sandbox: a unique violation aborts that savepoint rather than
  the enclosing sandbox transaction, so a single test can provoke a refusal and
  still read afterwards.
  """
  use Lagrange.Platform.DataCase, async: true

  @insert """
  INSERT INTO routing_project_labels (id, project_id, label, tenant_id, inserted_at, updated_at)
  VALUES ($1, $2, $3, $4, now() AT TIME ZONE 'utc', now() AT TIME ZONE 'utc')
  """

  describe "the label index" do
    @tag subject:
           "Lagrange.Hosting.Routing.DomainRegistration/refuses-label-already-held-another-project"
    test "refuses a label already held by another project" do
      tenant_id = Ash.UUID.generate()

      assert :ok = insert_label(Ash.UUID.generate(), "sunny-harbor", tenant_id)

      assert {:error, {"23505", constraint}} =
               insert_label(Ash.UUID.generate(), "sunny-harbor", tenant_id)

      assert constraint == "routing_project_labels_unique_label_index"
    end

    @tag subject:
           "Lagrange.Hosting.Routing.DomainRegistration/refuses-second-label-project-already-holds"
    test "refuses a second label for a project that already holds one" do
      tenant_id = Ash.UUID.generate()
      project_id = Ash.UUID.generate()

      assert :ok = insert_label(project_id, "sunny-harbor", tenant_id)

      assert {:error, {"23505", constraint}} =
               insert_label(project_id, "tempest-quay", tenant_id)

      assert constraint == "routing_project_labels_one_label_per_project_index"
    end

    @tag subject:
           "Lagrange.Hosting.Routing.DomainRegistration/leaves-two-distinct-labels-two-distinct-projects"
    test "leaves two distinct labels for two distinct projects alone" do
      tenant_id = Ash.UUID.generate()

      assert :ok = insert_label(Ash.UUID.generate(), "sunny-harbor", tenant_id)
      assert :ok = insert_label(Ash.UUID.generate(), "tempest-quay", tenant_id)
    end
  end

  defp insert_label(project_id, label, tenant_id) do
    result =
      Repo.transaction(fn ->
        params = [
          Ecto.UUID.dump!(Ash.UUID.generate()),
          Ecto.UUID.dump!(project_id),
          label,
          Ecto.UUID.dump!(tenant_id)
        ]

        case Repo.query(@insert, params) do
          {:ok, _} ->
            :ok

          {:error, %Postgrex.Error{postgres: %{code: code, constraint: constraint}}} ->
            Repo.rollback({postgres_code(code), constraint})
        end
      end)

    case result do
      {:ok, :ok} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  defp postgres_code(:unique_violation), do: "23505"
  defp postgres_code(code) when is_binary(code), do: code
  defp postgres_code(code), do: to_string(code)
end
