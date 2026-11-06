defmodule Lagrange.Hosting.ReconcileTest do
  @moduledoc """
  A live record absent from `list_running/0` fails only when the mechanism's
  `status/1` reports it absent or stopped: Docker lists only its owner's
  containers, and one created before the owner label runs unlisted. A browser
  sandbox, destroyed by its caller and recorded nowhere, is never listed, so
  reconciliation reaches only what hosting provisioned (`hosting/FR-001`).
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Hosting.OperationRecord
  alias Lagrange.Hosting.Reconcile
  alias Lagrange.Hosting.SandboxRecord
  alias Lagrange.Hosting.Test.Mechanism
  alias LagrangeBrowser.BrowserSandbox

  defmodule Unlisting do
    @moduledoc false
    defdelegate status(sandbox), to: Lagrange.Hosting.Test.Mechanism
    def list_running, do: {:ok, []}
  end

  defmodule Listing do
    @moduledoc false
    defdelegate provision(sandbox), to: Lagrange.Hosting.Test.Mechanism
    defdelegate start(sandbox), to: Lagrange.Hosting.Test.Mechanism
    defdelegate stop(sandbox), to: Lagrange.Hosting.Test.Mechanism
    defdelegate destroy(sandbox), to: Lagrange.Hosting.Test.Mechanism
    defdelegate status(sandbox), to: Lagrange.Hosting.Test.Mechanism
    defdelegate required_capabilities, to: Lagrange.Hosting.Test.Mechanism

    def list_running do
      refs =
        for {:start, %{listed: true} = sandbox} <- Mechanism.calls(),
            Mechanism.status_of(sandbox) == {:ok, :running},
            uniq: true,
            do: sandbox.mechanism_ref

      {:ok, refs}
    end
  end

  setup do
    {:ok, stack: Mechanism.install(:healthy, stack: :reconciling)}
  end

  @tag subject: "Lagrange.Hosting.Reconcile.reconcile_sandboxes/1"
  test "an unlisted record fails only on an absent or stopped status", %{stack: stack} do
    records =
      Map.new([:running, :absent, :stopped, :unknown, {:error, :mechanism_error}], fn answer ->
        record = running(stack)
        Mechanism.set_status(record, answer)
        {answer, record.id}
      end)

    assert {:ok, %{reconciled: 2, orphans: 0}} =
             Reconcile.reconcile_sandboxes(mechanisms: [{stack, Unlisting}])

    assert state(records[:running]) == :running
    assert state(records[:absent]) == :failed
    assert state(records[:stopped]) == :failed
    assert state(records[:unknown]) == :running
    assert state(records[{:error, :mechanism_error}]) == :running
  end

  @tag scenario: "hosting/FR-001/S1"
  test "a browser sandbox is not listed, so reconciling leaves it running", %{stack: stack} do
    dir = BrowserSandbox.workspace("reconcile-browser")

    assert {:ok, session} =
             BrowserSandbox.open(dir,
               mechanism: Listing,
               owner_ref: "reconcile-browser",
               run: fn _cmd, _args, _opts -> {"", 0} end
             )

    assert Mechanism.status_of(session.sandbox) == {:ok, :running}
    assert ExSandbox.list_running(Listing) == {:ok, []}

    mechanisms = [{stack, Listing}]
    assert {:ok, %{orphans: 0}} = Reconcile.reconcile_sandboxes(mechanisms: mechanisms)
    assert Reconcile.stop_unclaimed(mechanisms: mechanisms) == 0
    assert Mechanism.calls(session.sandbox) == [:provision, :start]
    refute Enum.any?(operations(), &(&1 =~ session.sandbox.mechanism_ref))

    assert :ok = BrowserSandbox.close(session, "reconcile test")
  end

  @tag scenario: "hosting/FR-001/S2"
  test "a running sandbox no record names is terminated and recorded", %{stack: stack} do
    record = running(stack, "fake-")
    orphan = Ash.UUID.generate()
    Mechanism.set_status(record, :running)
    Mechanism.set_status(orphan, :running)

    assert {:ok, %{orphans: 1}} = Reconcile.reconcile_sandboxes(mechanisms: [{stack, Mechanism}])

    assert Enum.any?(
             Mechanism.calls(),
             &match?({:destroy, %{mechanism_ref: "fake-" <> ^orphan}}, &1)
           )

    assert Enum.any?(operations(), &(&1 =~ "fake-" <> orphan))
    assert state(record.id) == :running
  end

  defp running(stack, prefix \\ "unlisted-") do
    id = Ash.UUID.generate()

    SandboxRecord
    |> Ash.Changeset.for_create(
      :provision,
      %{
        id: id,
        owner_ref: "owner-#{System.unique_integer([:positive])}",
        environment_ref: Ash.UUID.generate(),
        template_ref: "reconcile-template",
        mechanism: stack
      },
      authorize?: false
    )
    |> Ash.create!()
    |> Ash.update!(%{mechanism_ref: prefix <> id, address: "127.0.0.1:1"},
      action: :mark_running,
      authorize?: false
    )
  end

  defp operations do
    for record <- Ash.read!(OperationRecord, authorize?: false), do: record.failure_detail || ""
  end

  defp state(id), do: Ash.get!(SandboxRecord, id, authorize?: false).state
end

defmodule Lagrange.Hosting.ReconcileOwnerTest do
  @moduledoc "Two products on one Docker daemon list only their own sandboxes (`hosting/FR-001`)."
  # Sync: the Docker owner is application env, which the extension sets at boot.
  use ExUnit.Case, async: false

  alias ExSandbox.Mechanism.Docker

  setup do
    docker = Application.get_env(:ex_sandbox, :docker, [])
    LagrangeTestKit.State.global_config(:ex_sandbox, docker: Keyword.delete(docker, :owner))
  end

  @tag scenario: "hosting/FR-001/S3"
  test "a product lists only the sandboxes stamped with its own owner" do
    Lagrange.Hosting.Extension.children([])
    repo = Lagrange.Config.get_env(:lagrange_kernel, :repo).config()
    stamp = "ex_sandbox.owner=#{repo[:otp_app]}/#{repo[:database]}"
    sandbox = %ExSandbox.Sandbox{id: "s", owner_ref: "o", template_ref: "t"}

    assert stamp in Docker.create_args(sandbox)
    assert ("label=" <> stamp) in Docker.list_args()
    refute "label=ex_sandbox.owner=other_product/other_db" in Docker.list_args()
    refute Enum.any?(Docker.create_args(%{sandbox | listed: false}), &(&1 =~ "ex_sandbox.owner"))
  end
end
