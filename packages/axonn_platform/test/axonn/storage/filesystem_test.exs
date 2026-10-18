defmodule Axonn.Storage.FilesystemTest do
  @moduledoc """
  Where a run's files are, and what happens when nobody said (`022` FR-005).

  ## What these tests are guarding

  `Cli.Launch.port_options/3` raises without a `:storage_path`, since a call
  with no options would read another tenant's file. The path is **derived**
  rather than passed, so the interesting assertions here are the refusals: an
  unset root, a relative root, and a segment that could climb out of its own
  directory. A resolver that answered a plausible path for any of those
  would rebuild the boundary around the wrong place, and every layer above would
  still look correct.
  """
  # Sync: swaps Axonn.Storage.Filesystem.
  use ExUnit.Case, async: false
  # guards: agents-roles requirement: the platform chooses the working directory

  alias Axonn.Storage.Filesystem

  setup do
    previous = Application.get_env(:axonn, Filesystem)

    on_exit(fn ->
      case previous do
        nil -> Application.delete_env(:axonn, Filesystem)
        config -> Application.put_env(:axonn, Filesystem, config)
      end
    end)

    :ok
  end

  defp attribution(overrides \\ []) do
    n = System.unique_integer([:positive])

    %{
      tenant_ref: "tenant-#{n}",
      run_ref: "run-#{n}",
      environment_ref: "env-#{n}",
      interaction_ref: "stage-#{n}:plan"
    }
    |> Map.merge(Map.new(overrides))
  end

  describe "run_path/1 with a configured root" do
    setup do
      Application.put_env(:axonn, Filesystem, root: "/srv/axonn/tenants")
      :ok
    end

    @tag subject: "Axonn.Storage.Filesystem/root-tenant-run-order"
    test "is <root>/<tenant>/<run>, in that order" do
      attribution = attribution()

      assert {:ok, path} = Filesystem.run_path(attribution)

      assert path ==
               Path.join(["/srv/axonn/tenants", attribution.tenant_ref, attribution.run_ref])
    end

    @tag subject: "Axonn.Storage.Filesystem/two-runs-one-tenant-share"
    test "🔒 two runs of one tenant do not share a directory" do
      # One launch at a time per run, not per tenant: without this property the
      # second run's `prepare_agent_home!/1` empties the first's `$HOME`
      # mid-flight.
      tenant = "tenant-shared-#{System.unique_integer([:positive])}"

      assert {:ok, first} = Filesystem.run_path(attribution(tenant_ref: tenant, run_ref: "a"))
      assert {:ok, second} = Filesystem.run_path(attribution(tenant_ref: tenant, run_ref: "b"))

      refute first == second
    end

    @tag subject: "Axonn.Storage.Filesystem/two-tenants-never-resolve-under"
    test "🔒 two tenants never resolve under one another" do
      assert {:ok, a} = Filesystem.run_path(attribution(tenant_ref: "alpha", run_ref: "r"))
      assert {:ok, b} = Filesystem.run_path(attribution(tenant_ref: "beta", run_ref: "r"))

      refute String.starts_with?(a, b <> "/")
      refute String.starts_with?(b, a <> "/")
    end

    @tag subject: "Axonn.Storage.Filesystem/segment-climb-tenant-refused-naming"
    test "🔒 a segment that would climb out of its tenant is refused, naming the field only" do
      # `Path.join/1` accepts "../beta" happily and produces a path ABOVE the
      # tenant's own directory -- which confinement would then permit in full.
      for climb <- ["..", "../beta", "a/b", "/absolute", "", "with\\backslash"] do
        assert {:error, {:unsafe_storage_segment, :tenant_ref}} =
                 Filesystem.run_path(attribution(tenant_ref: climb)),
               "#{inspect(climb)} was accepted as a tenant directory name"
      end

      assert {:error, {:unsafe_storage_segment, :run_ref}} =
               Filesystem.run_path(attribution(run_ref: "../../etc"))
    end

    @tag subject: "Axonn.Storage.Filesystem/refusal-never-echoes-rejected-value"
    test "🔒 the refusal never echoes the rejected value" do
      # Same rule as `checked_env_pair!/1`: a segment that failed validation is
      # attacker-shaped by definition, and this error travels into logs.
      secret_shaped = "../sk-ant-not-a-real-key"

      assert {:error, {:unsafe_storage_segment, field}} =
               Filesystem.run_path(attribution(tenant_ref: secret_shaped))

      refute inspect(field) =~ "sk-ant"
      assert field == :tenant_ref
    end

    @tag subject: "Axonn.Storage.Filesystem/non-binary-segment-refused-rather"
    test "a non-binary segment is refused rather than coerced" do
      assert {:error, {:unsafe_storage_segment, :tenant_ref}} =
               Filesystem.run_path(attribution(tenant_ref: 42))
    end

    @tag subject: "Axonn.Storage.Filesystem/attribution-missing-tenant-refused-naming"
    test "an attribution missing the tenant is refused, naming what is absent" do
      assert {:error, {:attribution_incomplete, missing}} =
               Filesystem.run_path(%{run_ref: "r", interaction_ref: "s:plan"})

      assert :tenant_ref in missing
    end
  end

  describe "workspace_path/1" do
    setup do
      Application.put_env(:axonn, Filesystem, root: "/srv/axonn/tenants")
      :ok
    end

    @tag subject: "Axonn.Storage.Filesystem/root-tenant-workspaces-order"
    test "is <root>/<tenant>/workspaces/<environment>, in that order" do
      attribution = attribution()

      assert {:ok, path} = Filesystem.workspace_path(attribution)

      assert path ==
               Path.join([
                 "/srv/axonn/tenants",
                 attribution.tenant_ref,
                 "workspaces",
                 attribution.environment_ref
               ])
    end

    @tag subject: "Axonn.Storage.Filesystem/same-resolves-same-directory-twice"
    test "the same environment resolves to the same directory twice" do
      # ⚠️ Derived, never stored: a recorded path disagrees with the filesystem
      # the first time a deployment moves its storage root, and the agent then
      # searches an empty tree instead of failing.
      attribution = attribution()

      assert Filesystem.workspace_path(attribution) == Filesystem.workspace_path(attribution)
    end

    @tag subject: "Axonn.Storage.Filesystem/workspace-never-collides-run-directory"
    test "🔒 a workspace never collides with a run directory" do
      # Without the interposed `workspaces/` segment these are two different
      # kinds of thing in one namespace, separated only by which id space a UUID
      # came from -- and a collision would be a run writing scratch into a
      # project's files.
      attribution = attribution(run_ref: "same-id", environment_ref: "same-id")

      assert {:ok, run} = Filesystem.run_path(attribution)
      assert {:ok, workspace} = Filesystem.workspace_path(attribution)

      refute run == workspace
    end

    @tag subject: "Axonn.Storage.Filesystem/traversal-segment-refused-field-name"
    test "🔒 a traversal segment is refused by field name, never by value" do
      assert {:error, {:unsafe_storage_segment, :environment_ref}} =
               Filesystem.workspace_path(attribution(environment_ref: "../other-project"))

      assert {:error, {:unsafe_storage_segment, :tenant_ref}} =
               Filesystem.workspace_path(attribution(tenant_ref: ".."))
    end

    @tag subject: "Axonn.Storage.Filesystem/run-refuses-name-rather-inventing"
    test "🔒 a run with no environment refuses by name rather than inventing a directory" do
      # The whole point of the refusal. An agent handed an empty directory does
      # not fail -- it searches, spends its budget on filesystem archaeology,
      # and terminates having produced nothing with no error naming the cause.
      assert {:error, :environment_missing} =
               Filesystem.workspace_path(attribution(environment_ref: nil))
    end

    @tag subject: "Axonn.Storage.Filesystem/attribution-key-incomplete-missing"
    test "an attribution with no environment key at all is incomplete, not missing" do
      # A different fact from `:environment_missing`: that one is a run which
      # genuinely has no environment, this one is a caller that did not pass the
      # field. Collapsing them would report a deployment problem as a code one.
      assert {:error, {:attribution_incomplete, missing}} =
               Filesystem.workspace_path(%{tenant_ref: "t"})

      assert :environment_ref in missing
    end

    @tag subject: "Axonn.Storage.Filesystem/invocation-concept-gets-workspace-refusal"
    test "🔒 an invocation with no environment concept gets no workspace, not a refusal" do
      # `:none` and `nil` are two different facts and the pair above is what
      # keeps them apart. `Axonn.Design.Port.Cli` generates a variant for a
      # tenant rather than for a project, so it has no environment to name and
      # never did; refusing it would break a path that worked before workspaces
      # existed. A run that merely LOST its environment still refuses.
      assert {:ok, nil} = Filesystem.workspace_path(attribution(environment_ref: :none))

      assert {:error, :environment_missing} =
               Filesystem.workspace_path(attribution(environment_ref: nil)),
             "`:none` and `nil` collapsed into one answer, so either the design " <>
               "canvas is refused or a run with no environment gets no refusal"
    end

    @tag subject: "Axonn.Storage.Filesystem/unconfigured-root-refuses-same-way"
    test "an unconfigured root refuses the same way it does for a run" do
      Application.delete_env(:axonn, Filesystem)

      assert {:error, :storage_root_not_configured} = Filesystem.workspace_path(attribution())
    end
  end

  describe "ensure_workspace/1" do
    setup do
      root = Path.join(System.tmp_dir!(), "axonn-door-#{System.unique_integer([:positive])}")
      File.mkdir_p!(root)
      on_exit(fn -> File.chmod(root, 0o700) && File.rm_rf(root) end)
      Application.put_env(:axonn, Filesystem, root: root)
      %{root: root}
    end

    @tag subject: "Axonn.Storage.Filesystem/creates-workspace-puts-under-version"
    test "creates the workspace and puts it under version control", %{root: root} do
      assert {:ok, path} = Filesystem.ensure_workspace(attribution())

      assert String.starts_with?(path, root)
      assert File.dir?(path)
      assert File.dir?(Path.join(path, ".git"))
    end

    @tag subject: "Axonn.Storage.Filesystem/idempotent-way-door-caller-comes"
    test "is idempotent, the way a door that every caller comes through has to be" do
      attribution = attribution()

      assert {:ok, path} = Filesystem.ensure_workspace(attribution)
      File.write!(Path.join(path, "mix.exs"), "# generated")

      assert {:ok, ^path} = Filesystem.ensure_workspace(attribution)
      assert File.read!(Path.join(path, "mix.exs")) == "# generated"
    end

    @tag subject: "Axonn.Storage.Filesystem/invocation-concept-gets-workspace"
    test "an invocation with no environment concept gets no workspace" do
      assert {:ok, nil} = Filesystem.ensure_workspace(attribution(environment_ref: :none))
    end

    # ⚠️ The reason the rescue exists: an unwritable root is a deployment
    # fact the caller reports, not a `File.Error` escaping through a contract
    # that promises a tuple.
    @tag subject: "Axonn.Storage.Filesystem/unwritable-root-refuses-name-rather"
    test "an unwritable root refuses by name rather than raising", %{root: root} do
      File.chmod!(root, 0o500)

      assert {:error, {:storage_unavailable, message}} =
               Filesystem.ensure_workspace(attribution())

      assert message =~ "could not make directory"
    end

    @tag subject: "Axonn.Storage.Filesystem/root-configured-refuses-before-touching"
    test "a root that is not configured refuses before touching disk" do
      Application.delete_env(:axonn, Filesystem)

      assert {:error, :storage_root_not_configured} = Filesystem.ensure_workspace(attribution())
    end
  end

  describe "run_path/1 without a usable root" do
    @tag subject: "Axonn.Storage.Filesystem/unconfigured-root-refuses-name-rather"
    test "🔒 an unconfigured root refuses by name rather than choosing a temp directory" do
      Application.delete_env(:axonn, Filesystem)

      assert Filesystem.root() == nil
      assert {:error, :storage_root_not_configured} = Filesystem.run_path(attribution())
    end

    @tag subject: "Axonn.Storage.Filesystem/empty-root-same-refusal-path"
    test "an empty root is the same refusal, not a path relative to nothing" do
      Application.put_env(:axonn, Filesystem, root: "")

      assert {:error, :storage_root_not_configured} = Filesystem.run_path(attribution())
    end

    @tag subject: "Axonn.Storage.Filesystem/relative-root-refused-resolve-against"
    test "🔒 a relative root is refused -- it would resolve against the deployment root" do
      # The BEAM's working directory is the deployment unit holding the database,
      # billing and model credentials (013). Confining a CLI to a path derived
      # from it points the boundary at exactly what it exists to exclude.
      Application.put_env(:axonn, Filesystem, root: "tenant-storage")

      assert {:error, {:storage_root_not_absolute, "tenant-storage"}} =
               Filesystem.run_path(attribution())
    end
  end

  describe "remove_tenant/1" do
    setup do
      root = Path.join(System.tmp_dir!(), "fs-remove-#{System.unique_integer([:positive])}")
      Application.put_env(:axonn, Filesystem, root: root)
      on_exit(fn -> File.rm_rf(root) end)
      %{root: root}
    end

    @tag subject: "Axonn.Storage.Filesystem/removes-one-tenant-tree-leaves"
    test "removes one tenant's tree and leaves a sibling's", %{root: root} do
      doomed = Path.join([root, "tenant-a", "workspaces", "env"])
      sibling = Path.join([root, "tenant-b", "workspaces", "env"])
      for dir <- [doomed, sibling], do: File.mkdir_p!(dir)
      File.write!(Path.join(doomed, "index.html"), "a")
      File.write!(Path.join(sibling, "index.html"), "b")

      assert :ok = Filesystem.remove_tenant("tenant-a")

      refute File.exists?(Path.join(root, "tenant-a"))
      assert File.read!(Path.join(sibling, "index.html")) == "b"
      assert :ok = Filesystem.remove_tenant("tenant-a")
    end

    @tag subject: "Axonn.Storage.Filesystem/refuses-segment-climbs-root"
    test "refuses a segment that climbs out of the root", %{root: root} do
      File.mkdir_p!(Path.join(root, "x"))

      assert {:error, {:unsafe_storage_segment, :tenant_ref}} = Filesystem.remove_tenant("../x")
      assert {:error, {:unsafe_storage_segment, :tenant_ref}} = Filesystem.remove_tenant("..")
      assert File.exists?(Path.join(root, "x"))
    end

    @tag subject: "Axonn.Storage.Filesystem/ok-root-configured"
    test "is :ok when no root is configured" do
      Application.delete_env(:axonn, Filesystem)
      assert :ok = Filesystem.remove_tenant("tenant-a")
    end
  end
end
