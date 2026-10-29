defmodule Lagrange.Repo.Migrations.ConfirmAccountsAdmittedBeforeTheGate do
  @moduledoc """
  Backfills `users.confirmed_at` for accounts that were already let in before
  `require_confirmed_with :confirmed_at` refused unconfirmed password sign-ins
  (`accounts/FR-017`, design D4, Migration Plan step 1).

  Without it the gate is a lockout, not a gate. Registration never set
  `confirmed_at` -- `require_interaction?` sends a link, it does not confirm --
  so every account made through the front door before the gate is unconfirmed,
  and every one of them was signed in by the act of registering.

  ## What counts as "signed in at least once"

  Nothing records a sign-in as such. `sign_in_with_password` is a read, so
  `identity_events` never sees it, and the account carries no last-seen column.
  Two things are evidence, and the backfill takes either:

    * **A session token.** `store_all_tokens? true` stores every minted token
      under the subject `user?id=<id>`. Purpose `user` and `sign_in` are
      sessions; `revocation` is a session that was ended, which proves the
      session existed. `confirm_new_user` and the reset purposes are not
      evidence: they are mailed, and prove nothing was ever opened.
    * **An act performed as that account.** `identity_events.actor_user_id` is
      written only when the action's actor is the user, and an actor is a
      session.

  ⚠️ MEASURED 2026-09-16: `:register_with_password` itself stores a `user`
  token, so on a database this migration runs against, "holds a session token"
  and "registered through the action" are the same set. That is the honest
  answer for rows made before the gate, because registering through the front
  door put that token into a session. It is **not** an answer the gate may
  reuse afterwards, which is why this is a one-off backfill and not a rule.

  ## Who this still leaves out, and how they get in

  `AshAuthentication.TokenResource.Expunger` deletes a token once it expires.
  An account that registered, performed no attributable act, and stayed away
  longer than the token lifetime has no evidence left and stays unconfirmed.
  That account is not locked out: `:reset_password_with_token` is in
  `auto_confirm_actions`, so following a reset link proves the address and
  confirms it, and so does a magic link. Inventing a confirmation for an
  account with nothing to infer from would be worse than the detour.

  ## Why `down` does nothing

  Rolling back cannot tell a confirmation this migration inferred from one a
  person made by following a link, and clearing the column for both would lock
  out real confirmations to undo a guess. Design D4's rollback removes the gate,
  which leaves the backfilled values harmless.
  """
  use Ecto.Migration

  def up, do: execute(backfill())

  def down, do: :ok

  @doc false
  def backfill do
    """
    UPDATE users AS u
       SET confirmed_at = (now() AT TIME ZONE 'utc')
     WHERE u.confirmed_at IS NULL
       AND (
         EXISTS (
           SELECT 1
             FROM tokens AS t
            WHERE t.subject = 'user?id=' || u.id::text
              AND t.purpose IN ('user', 'sign_in', 'revocation')
         )
         OR EXISTS (
           SELECT 1
             FROM identity_events AS e
            WHERE e.actor_user_id = u.id
         )
       )
    """
  end
end
