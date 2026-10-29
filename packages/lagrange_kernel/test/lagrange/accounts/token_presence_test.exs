defmodule Lagrange.Accounts.TokenPresenceTest do
  @moduledoc """
  `Lagrange.Accounts.User` requires token presence for authentication (017).

  ## ⚠️ Every revocation requirement rests on this one option

  `require_token_presence_for_authentication?` defaults to **`false`**: a JWT
  then authenticates on its signature alone, and
  `AshAuthentication.TokenResource.Actions.revoke_jti/4` writes a record nothing
  consults. `FR-030` (a withdrawn membership reaches an open session), `FR-031`
  (an organization leaving `active` stops its sessions) and revoked access become
  no-ops with no error: the user restores the session by reloading.

  No functional test observes it: sign-in, sign-out and revocation all work. A
  replayed credential after revocation is the behavioural counterpart; this is
  the structural one. `store_all_tokens?` is the other half: presence can only
  be required of tokens that were stored.

  The installer sets both; a hand-written resource, a tidy-up or
  `mix ash_authentication.upgrade` rewriting the `tokens` block can drop one.

  ## Why the DSL, not grep

  `AshAuthentication.Info` reads compiled DSL state, so it sees the value
  however it arrived — written literally, defaulted, or set by an extension. A
  grep would report safety for a resource that never declared the option.
  """
  use ExUnit.Case, async: true
  # guards: 1325bba04, the auth installer left token presence off, so revoked tokens worked
  # guards: unstated -- an open session stops when access is withdrawn or the user is inactive

  @tag subject: "Lagrange.Accounts.User/require-token-presence-authentication-true"
  test "require_token_presence_for_authentication? is true" do
    assert AshAuthentication.Info.authentication_tokens_require_token_presence_for_authentication?(
             Lagrange.Accounts.User
           ) == true,
           """
           `Lagrange.Accounts.User` does not require token presence for authentication.

           This is the library DEFAULT, so it is what a resource that never
           mentions the option gets. Under it, a JWT authenticates on its
           signature alone and `Lagrange.Accounts.Token` is never read -- so
           `revoke_jti/4` writes a row nothing consults, and FR-030, FR-031 and
           revoked access all become no-ops that raise nothing and fail no test.

           Restore it in the `authentication do tokens do ... end end` block:

               require_token_presence_for_authentication? true
           """
  end

  @tag subject: "Lagrange.Accounts.User/store-tokens-true"
  test "store_all_tokens? is true" do
    assert AshAuthentication.Info.authentication_tokens_store_all_tokens?(Lagrange.Accounts.User) ==
             true,
           """
           `Lagrange.Accounts.User` does not store all tokens.

           Requiring a token to be present can only work if the token was
           recorded. With this false, `require_token_presence_for_authentication?`
           has nothing to find and refuses valid sessions -- or, depending on the
           path, silently stops checking. The two options are one decision.
           """
  end

  @tag subject: "Lagrange.Accounts.User/tokens-enabled-point-axonn-accounts"
  test "tokens are enabled and point at Lagrange.Accounts.Token" do
    # The assertions above read options on a `tokens` block. This is what makes
    # that block mean anything: with `enabled? false` the two options above are
    # inert configuration, and both assertions still pass.
    assert AshAuthentication.Info.authentication_tokens_enabled?(Lagrange.Accounts.User) == true,
           "`Lagrange.Accounts.User` has tokens disabled; the options above are inert"

    assert AshAuthentication.Info.authentication_tokens_token_resource(Lagrange.Accounts.User) ==
             {:ok, Lagrange.Accounts.Token},
           """
           `Lagrange.Accounts.User` does not name `Lagrange.Accounts.Token` as its
           token resource.

           That resource is what presence is required *of*, and what revocation
           writes to. A different one, or none, and the two are looking at
           different tables.
           """
  end
end
