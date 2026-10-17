defmodule Axonn.Accounts.Unisender.SendingIdentityTest do
  @moduledoc """
  `accounts/FR-006` — every identity email leaves under one configured sending
  identity, and no module that composes one names an address of its own.

  ## Two halves, and the second is the one that lasts

  S1 asserts the address that leaves. It would pass against three senders that
  each hardcode the *same* correct literal, which is exactly the state this
  change replaces — `noreply@example.com` was three identical literals, and it
  was wrong in three places at once.

  S2 is therefore the requirement's real teeth: a source assertion that no
  sender contains an email-address literal at all. It is weak by construction,
  in the way `Axonn.Design.Refero.EndpointUniquenessTest` concedes its own
  check is — a sender could compute an address from parts — and it catches the
  failure that actually happens, which is a fourth sender copied from a third.
  """
  use Axonn.Platform.DataCase, async: true
  use Oban.Testing, repo: Axonn.Platform.TestRepo

  import Swoosh.TestAssertions

  alias Axonn.Accounts.Invitation
  alias Axonn.Accounts.User
  alias Axonn.Mailer.Identity

  @senders_glob "axonn/lib/axonn/accounts/**/senders/*.ex"

  # Matches an addr-spec written as a literal. Deliberately loose on the local
  # part and anchored on the `@` plus a dotted domain, because what must not
  # appear is *any* address, not a particular one.
  @address ~r/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/

  defp repo_root, do: Path.expand("../../../../../..", __DIR__)

  # ⚠️ A wrong root makes a scan of zero files, which reads as "no literals
  # found" and as "no reader found" -- one vacuous pass and one unsatisfiable
  # failure. Assert the root before scanning through it.
  defp apps_root do
    root = Path.join(repo_root(), "apps")
    assert File.dir?(root), "repo_root/0 does not resolve to the repository: #{repo_root()}"
    root
  end

  defp drain_identity_mail do
    for job <- all_enqueued(queue: :identity_mail) do
      assert :ok = perform_job(Module.safe_concat([job.worker]), job.args)
    end
  end

  describe "the configured sending identity" do
    @tag scenario: "accounts/FR-006/S1"
    test "is what every identity email is sent from" do
      {name, address} = Identity.from()

      user = %User{id: Ash.UUID.generate(), email: Ash.CiString.new("recipient@example.test")}

      invitation = %Invitation{
        id: Ash.UUID.generate(),
        email: Ash.CiString.new("invitee@example.test"),
        tenant_id: Ash.UUID.generate(),
        expires_at: DateTime.add(DateTime.utc_now(), 7, :day)
      }

      Axonn.Accounts.User.Senders.SendNewUserConfirmationEmail.send(user, "tok-confirm", [])
      Axonn.Accounts.User.Senders.SendPasswordResetEmail.send(user, "tok-reset", [])
      Axonn.Accounts.Invitation.Senders.SendInvitationEmail.deliver(invitation)

      drain_identity_mail()

      # Three messages, one identity. `assert_email_sent/1` is called once per
      # message rather than once with a disjunction, so a single sender that
      # kept a literal fails rather than being masked by its two neighbours.
      for _each <- 1..3 do
        assert_email_sent(fn email -> email.from == {name, address} end)
      end
    end
  end

  describe "no sender names an address" do
    @tag scenario: "accounts/FR-006/S2"
    test "the sender modules contain no email-address literal" do
      offenders =
        apps_root()
        |> Path.join(@senders_glob)
        |> Path.wildcard()
        |> Enum.flat_map(fn path ->
          path
          |> File.read!()
          |> then(&Regex.scan(@address, &1))
          |> Enum.map(fn [match | _rest] -> {Path.relative_to(path, repo_root()), match} end)
        end)

      assert offenders == [],
             """
             A module that composes identity mail names an email address.
             The address belongs to `Axonn.Mailer.Identity` (`accounts/FR-006`).

             #{Enum.map_join(offenders, "\n", fn {path, match} -> "  #{path}: #{match}" end)}
             """
    end
  end
end
