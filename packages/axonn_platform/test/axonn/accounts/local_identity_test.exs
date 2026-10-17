defmodule Axonn.Accounts.LocalIdentityTest do
  @moduledoc """
  A locally deployed Studio establishes identity and performs
  organization-scoped work with **zero** network requests to a remote authority,
  verified by observing egress.

  ## Why this file does not assert on configuration

  The weaker version of this test reads `config :axonn, Axonn.Mailer, adapter:
  Swoosh.Adapters.Test`, or checks that `AshAuthentication.Info.strategies/1`
  lists no OAuth2 strategy, and concludes that nothing was sent. That tests the
  setting. It stays green the day a first-run path acquires a client that never
  consults it — which is the only way this requirement realistically breaks.

  So `Axonn.TestSupport.EgressObserver` traces the socket calls themselves, for
  every process, while the first-run path runs. See that module for what it
  covers and what it cannot.

  ## Why the instrument is tested before the requirement is

  "Zero requests happened" passes just as readily when nothing was measuring.
  `Axonn.Application.start/2` carries the comment recording what that cost this
  repository once. The first `describe` block here is the oracle for the second:
  it makes a connection that must be reported and requires the report, in the
  same run, on the same instrument. `EgressObserver.observe/1` additionally
  proves itself live on every single call, and raises rather than returning an
  empty list it did not earn.
  """

  # Alone: `EgressObserver` traces every process on the node, and an async
  # test that traces itself meanwhile is refused.
  use Axonn.Platform.DataCase, async: false
  # guards: unstated -- a self-contained deployment makes no remote network call

  use Oban.Testing, repo: Axonn.Platform.TestRepo

  import Swoosh.TestAssertions

  alias Axonn.Accounts.LocalIdentity
  alias Axonn.Scope
  alias Axonn.TestSupport.EgressObserver
  alias Axonn.TestSupport.Generators
  alias Axonn.TestSupport.Notes

  # ⚠️ `:real_schemas` stays: `EgressObserver` below watches connections made
  # from processes this test does not own, which the sandbox's single shared
  # connection hides.
  #
  # What the owner of the machine chooses at install. `LocalIdentity` refuses to
  # invent one -- see that module, and `Axonn.Accounts.NoHandwrittenAuthTest`.
  @install_password "the-owner-of-this-machine"

  describe "the instrument (this file's own oracle)" do
    test "reports a connection made to a destination outside this machine" do
      {sentinel_address, sentinel_port} = EgressObserver.sentinel()

      {_result, events} = EgressObserver.observe(fn -> EgressObserver.dial_sentinel() end)

      remote = EgressObserver.remote(events)

      assert remote != [],
             "the observer reported no remote egress for a connection deliberately made to " <>
               "#{inspect(sentinel_address)}:#{sentinel_port}. Every other assertion in this " <>
               "file would be vacuous.\n\nAll events:\n#{EgressObserver.describe(events)}"

      assert Enum.any?(remote, &(&1.destination == sentinel_address and &1.port == sentinel_port))
    end

    test "does not report a loopback connection as remote" do
      # Without this, "zero remote egress" would be satisfied by an observer
      # that calls everything remote *and* one that calls everything local; the
      # pair of tests pins it between them.
      {:ok, listener} = :gen_tcp.listen(0, [:binary, ip: {127, 0, 0, 1}, active: false])
      {:ok, port} = :inet.port(listener)
      on_exit(fn -> :gen_tcp.close(listener) end)

      {_result, events} =
        EgressObserver.observe(fn ->
          {:ok, socket} = :gen_tcp.connect({127, 0, 0, 1}, port, [], 1_000)
          :gen_tcp.close(socket)
        end)

      assert EgressObserver.remote(events) == [],
             EgressObserver.describe(EgressObserver.remote(events))

      assert Enum.any?(events, &(&1.class == :loopback and &1.port == port)),
             "the loopback connection was not observed at all:\n" <>
               EgressObserver.describe(events)
    end
  end

  describe "first run (FR-050)" do
    test "establishes a confirmed identity and reaches no remote authority" do
      {{:ok, user, origin}, events} = EgressObserver.observe(fn -> establish() end)

      assert origin == :created
      assert to_string(user.email) == LocalIdentity.email()

      # Confirmed in the changeset rather than by a link someone has to receive.
      # An unconfirmed local user is a deployment that cannot sign itself in and
      # has nowhere to ask.
      assert user.confirmed_at != nil

      assert_zero_remote_egress(events)
    end

    test "refuses to invent a credential when the install supplied none" do
      # The alternative -- generating one -- is what the first draft did, and it
      # produces the deployment's only account with a password nobody knows.
      # SC-005 forbids identity code minting its own cryptographic material;
      # this is the behavioural half of that, beside
      # `Axonn.Accounts.NoHandwrittenAuthTest`'s structural search.
      assert LocalIdentity.establish() == {:error, :password_required}

      # Once the identity exists there is nothing left to choose, so later boots
      # need no password at all -- the deployment prompts once, not every time.
      assert {:ok, user, :created} = establish()
      assert {:ok, same, :existing} = LocalIdentity.establish()
      assert same.id == user.id
    end

    test "sends no email while doing it" do
      establish!()

      # The egress assertion above cannot see this on its own: `:test` binds
      # `Axonn.Mailer.CaptureAdapter`, which delivers in-process and opens no
      # socket. A deployment binding the real Unisender Go adapter would, and
      # this is what keeps `:establish_local_identity` in the confirmation
      # add-on's `auto_confirm_actions`.
      assert_no_email_sent()

      # ⚠️ Senders enqueue rather than deliver, so `assert_no_email_sent/0`
      # alone passes over a queued confirmation. Assert on the queue too.
      refute_enqueued(worker: Axonn.Accounts.IdentityMail)
    end

    test "a second run returns the same identity rather than a second user" do
      {:ok, first, :created} = establish()

      {{:ok, second, origin}, events} = EgressObserver.observe(fn -> establish() end)

      assert origin == :existing
      assert second.id == first.id

      assert_zero_remote_egress(events)
    end
  end

  describe "organization-scoped work (SC-010)" do
    test "the local identity performs organization-scoped work with no remote egress" do
      user = establish!()

      {{tenant, note, visible}, events} =
        EgressObserver.observe(fn ->
          # Tenant lifecycle is admin-only, so provisioning uses a
          # platform actor. The organization-scoped *work* below is the local
          # user's, which is the half SC-010 is about.
          tenant = Generators.Tenancy.active_tenant()
          {:ok, scope} = Scope.for_tenant(tenant, actor: user)

          # The actor is carried on locally performed
          # organization-scoped work exactly as it is on the hosted deployment.
          assert scope.actor.id == user.id

          {:ok, note} = Notes.create_note("written locally", scope: scope)
          {:ok, visible} = Notes.list_notes(scope: scope)

          {tenant, note, visible}
        end)

      assert tenant.state == :active
      assert Enum.map(visible, & &1.id) == [note.id]

      assert_zero_remote_egress(events)
    end
  end

  defp establish, do: LocalIdentity.establish(password: @install_password)
  defp establish!, do: LocalIdentity.establish!(password: @install_password)

  # The local data store is part of the deployment; a remote authority is not.
  # On a developer host `AXONN_DB_HOST` is unset and this reduces to
  # `"localhost"`, which is already classified as loopback, so the allowance
  # changes nothing there. It exists so that a run whose Postgres is a separate
  # container -- `docker/compose.isolation.yml` sets `AXONN_DB_HOST=postgres` --
  # reports its database as the database rather than as an authority.
  #
  # ⚠️ It names one host and nothing else. Any other destination, by name or by
  # address, still fails.
  defp database_peers do
    [Application.get_env(:axonn, Axonn.Platform.TestRepo)[:hostname] || "localhost"]
  end

  defp assert_zero_remote_egress(events) do
    remote = EgressObserver.remote(events, except: database_peers())

    assert remote == [],
           """
           SC-010 requires zero network requests to a remote authority, and #{length(remote)} \
           outbound connection(s) were observed:

           #{EgressObserver.describe(remote)}

           Everything observed:

           #{EgressObserver.describe(events)}
           """
  end
end
