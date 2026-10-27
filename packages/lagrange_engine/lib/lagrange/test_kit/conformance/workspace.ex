if Mix.env() == :test do
  defmodule Lagrange.Engine.Workspace.Conformance do
    @moduledoc """
    The file-and-git half of `Lagrange.Engine.Workspace` every adapter is held to
    (`verification/FR-037`):

        use ExUnit.Case, async: true
        use Lagrange.Engine.Workspace.Conformance, adapter: MyWorkspace
    """
    @moduledoc tier: :internal

    defmacro __using__(opts) do
      quote bind_quoted: [opts: opts] do
        @adapter Keyword.fetch!(opts, :adapter)

        setup do
          %{tenant: Ecto.UUID.generate(), place: Ecto.UUID.generate()}
        end

        describe "workspace conformance (#{inspect(@adapter)})" do
          @tag subject: "Lagrange.Engine.Workspace#behaviour/#{inspect(@adapter)}"
          test "declares the workspace behaviour" do
            behaviours = Keyword.get_values(@adapter.module_info(:attributes), :behaviour)
            assert Lagrange.Engine.Workspace in List.flatten(behaviours)
          end

          @tag subject: "Lagrange.Engine.Workspace#isolation/#{inspect(@adapter)}"
          test "a run's file is not seen from another run's directory", %{tenant: tenant} do
            [mine, theirs] = for _ <- 1..2, do: Ecto.UUID.generate()

            assert {:ok, my_path} = @adapter.run_path(%{tenant_ref: tenant, run_ref: mine})
            assert {:ok, their_path} = @adapter.run_path(%{tenant_ref: tenant, run_ref: theirs})

            assert {:ok, stranger_path} =
                     @adapter.run_path(%{tenant_ref: Ecto.UUID.generate(), run_ref: mine})

            assert length(Enum.uniq([my_path, their_path, stranger_path])) == 3

            File.mkdir_p!(my_path)
            File.write!(Path.join(my_path, "plan.md"), "mine")

            refute File.exists?(Path.join(their_path, "plan.md"))
            refute File.exists?(Path.join(stranger_path, "plan.md"))
          end

          @tag subject: "Lagrange.Engine.Workspace#ensure/#{inspect(@adapter)}"
          test "an ensured workspace is a repository found again by its tenant and place",
               %{tenant: tenant, place: place} do
            assert {:ok, root} = @adapter.ensure_workspace_for(tenant, place)
            assert {:ok, ^root} = @adapter.workspace_for(tenant, place)

            assert {:ok, ^root} =
                     @adapter.workspace_path(%{tenant_ref: tenant, environment_ref: place})

            assert {:ok, other} = @adapter.ensure_workspace_for(Ecto.UUID.generate(), place)
            refute other == root

            assert {:ok, []} = @adapter.status(root)
          end

          @tag subject: "Lagrange.Engine.Workspace#checkpoint/#{inspect(@adapter)}"
          test "a written file shows in the status and is committed by a checkpoint",
               %{tenant: tenant, place: place} do
            {:ok, root} = @adapter.ensure_workspace_for(tenant, place)
            File.write!(Path.join(root, "index.html"), "<p>hello</p>")

            assert {:ok, [line]} = @adapter.status(root)
            assert line =~ "index.html"

            @adapter.checkpoint(root, @adapter.platform_author())

            assert {:ok, sha} = @adapter.head(root)
            assert sha =~ ~r/^[0-9a-f]{40}$/
            assert {:ok, []} = @adapter.status(root)
          end

          @tag subject: "Lagrange.Engine.Workspace#missing/#{inspect(@adapter)}"
          test "no place is no workspace, and a missing one is refused" do
            assert {:ok, nil} = @adapter.workspace_path(%{environment_ref: :none})

            assert {:error, :environment_missing} =
                     @adapter.workspace_path(%{environment_ref: nil})
          end
        end
      end
    end
  end
end
