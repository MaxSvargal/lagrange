defmodule Lagrange.Accounts.NoHandwrittenAuthTest do
  @moduledoc """
  Credential handling is the dependency's, not ours.

  `SC-005` is a claim about absence, so it is written as a search: every way to
  hand-roll password hashing, token minting or session-based authentication is
  enumerated, and the first-party source tree is asserted to contain none of
  them. Anyone can check it without reading the implementation.

  The search is blunt because the requirement is absolute. The fault it catches
  is a convenience: a password-check helper for a seed script, a route that
  signs its own `Phoenix.Token`, a `put_session(conn, :user_id, id)` in a
  controller. Each is a second authentication path that `ash_authentication`'s
  revocation does not reach.

  Not searched for repository-wide: `:crypto.strong_rand_bytes/1`, which has
  legitimate non-identity uses (`Acme.Hosting.DataStore` role passwords,
  `Lagrange.Metering.Changes.DeidentifyTenantRecords` HMAC keys). It is searched
  for inside identity code only, where it has none.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- an open session stops when access is withdrawn or the user is inactive

  @root Path.join(__DIR__, "../../../../..") |> Path.expand()

  # First-party source only. `deps/` is what we defer to, so scanning it would
  # fail on the correct implementation; the extracted `ex_sandbox` and
  # `ash_sandbox` packages live there and are covered by their own gates.
  #
  # ⚠️ Every entry must name an existing package: a missing one makes
  # `source_files/1` return `[]`, and the "the search is looking at something"
  # test below goes red.
  @app_lib_dirs ~w(lagrange_kernel lagrange_billing lagrange_storage lagrange_web_kit lagrange_admin_kit)

  # Deliberately blunt. Each fragment is a call that only appears when
  # something here is doing the dependency's job.
  @handwritten_credentials [
    # Password hashing, called directly rather than through
    # `AshAuthentication.BcryptProvider`.
    "Bcrypt.hash_pwd_salt",
    "Bcrypt.verify_pass",
    "Bcrypt.add_hash",
    "Bcrypt.check_pass",
    "Bcrypt.no_user_verify",
    "Argon2.",
    "Pbkdf2.",
    "Comeonin",
    # Token minting and verification outside `AshAuthentication`'s token
    # resource -- a token this signs is one the token resource cannot revoke.
    "Joken.",
    "JOSE.",
    "Phoenix.Token.sign",
    "Phoenix.Token.verify",
    "Plug.Crypto.sign",
    "Plug.Crypto.verify",
    "Plug.Crypto.MessageVerifier",
    # A second session mechanism, keyed by identity. `AshAuthentication`'s own
    # session key is written by `AshAuthentication.Plug.Helpers.store_in_session/2`.
    ~s|put_session(conn, :user_id|,
    ~s|put_session(conn, "user_id"|,
    ~s|put_session(conn, :user_token|,
    ~s|put_session(conn, "user_token"|,
    ~s|put_session(conn, :current_user|,
    ~s|put_session(conn, "current_user"|
  ]

  # Inside identity code these have no legitimate use: a token minted from raw
  # randomness is one the token resource never sees, so `FR-030`'s revocation
  # cannot reach it.
  @handrolled_randomness ["strong_rand_bytes", ":crypto.hash", ":crypto.mac"]

  # Named exceptions, each a file the premise above does not hold for.
  #
  # An API token (`accounts/FR-038`) is a bearer key a program presents, not a
  # sign-in session: minted once, shown once, stored only as a SHA-256. It is
  # revoked through its own row (`ApiToken`'s `:revoke` sets `revoked_at`,
  # which `Secret.authenticate/1` refuses), not through `Lagrange.Accounts.Token`,
  # whose JWTs it never was.
  #
  # A messenger link token (`accounts/FR-040`) binds a chat to a person who is
  # already signed in: spent once, expiring, stored only as a SHA-256. It never
  # signs anyone in.
  @randomness_exceptions %{
    "packages/lagrange_kernel/lib/lagrange/accounts/api_token/secret.ex" =>
      :bearer_api_key_hashed_at_rest,
    "packages/lagrange_kernel/lib/lagrange/accounts/messenger_link.ex" =>
      :one_time_chat_link_hashed_at_rest,
    "packages/lagrange_kernel/lib/lagrange/accounts/messenger_link/changes/issue_token.ex" =>
      :one_time_chat_link_hashed_at_rest
  }

  # The admin step-up (`operators/FR-008`) signs the time an already signed-in
  # operator confirmed a second factor, checked against that operator's id and
  # kept a minute. It signs no one in; revoking the session still ends access.
  #
  # A paid download link (`billing/FR-1965`) signs a fulfilment row's id; the
  # row, not the signature, holds its expiry and uses. It signs no one in.
  #
  # A visitor session (`accounts/FR-102`) is a tenant application's sign-in,
  # not the platform's: tenant apps carry no `ash_authentication`. The cookie
  # signs a session id kept in the package's store, so `end_all/2` revokes it.
  @credential_exceptions %{
    "packages/lagrange_admin_kit/lib/lagrange_admin_web/step_up.ex" =>
      :step_up_time_of_a_signed_in_operator,
    "packages/order_core/lib/order_core/fulfilment/download.ex" => :download_link_of_a_paid_line,
    "packages/visitor_sign_in/lib/visitor_sign_in/session.ex" =>
      :tenant_app_visitor_session_revoked_in_its_store
  }

  # Dev tooling that runs in a developer's checkout and writes generated apps'
  # source; neither is a credential path of the platform.
  @tooling ~w(packages/lagrange_gen/ packages/gatehouse/ packages/gatehouse_openspec/)

  defp source_files(dir) do
    Path.wildcard(Path.join([@root, "packages", dir, "lib", "**", "*.ex"]))
  end

  defp all_source_files,
    do:
      Enum.reject(
        Path.wildcard(Path.join([@root, "packages", "*", "lib", "**", "*.ex"])),
        &String.starts_with?(Path.relative_to(&1, @root), @tooling)
      )

  # Prose discusses these fragments in order to forbid them -- this very file
  # would fail its own search if it were in scope -- so the search runs against
  # code. Comment lines start with `#` after optional whitespace; the leading
  # `@moduledoc` heredoc is stripped too.
  defp code_of(path) do
    source = File.read!(path)

    source
    |> String.split(~s("""), parts: 3)
    |> case do
      [_before, _moduledoc, rest] -> rest
      _ -> source
    end
    |> String.split("\n")
    |> Enum.reject(&(String.trim_leading(&1) |> String.starts_with?("#")))
    |> Enum.join("\n")
  end

  defp offenders(files, fragments) do
    for path <- files,
        code = code_of(path),
        fragment <- fragments,
        String.contains?(code, fragment),
        do: {Path.relative_to(path, @root), fragment}
  end

  @tag subject: "Lagrange.Accounts.Token/search-looking-something"
  test "the search is looking at something" do
    files = all_source_files()

    assert length(files) > 100,
           """
           Only #{length(files)} source files were found under #{@root}.

           The search below has been passing over an almost-empty list. Either
           the repository moved, or `@app_lib_dirs` no longer names the packages.
           """

    # Named, because a glob that silently stopped matching `lagrange_web_kit`
    # would still satisfy the count above from the others -- and the web layer
    # is where a hand-written session is most likely to be written.
    for dir <- @app_lib_dirs do
      refute source_files(dir) == [],
             "no `.ex` files found under packages/#{dir}/lib -- the search does not cover it"
    end
  end

  @tag subject: "Lagrange.Accounts.Token/first-party-source-hashes-credentials"
  test "no first-party source hashes credentials, mints tokens, or keys a session by identity" do
    for path <- Map.keys(@credential_exceptions) do
      assert File.exists?(Path.join(@root, path)), "#{path} is excepted but no longer exists"
    end

    found =
      all_source_files()
      |> offenders(@handwritten_credentials)
      |> Enum.reject(fn {path, _fragment} -> Map.has_key?(@credential_exceptions, path) end)

    assert found == [],
           """
           Hand-written credential handling found:

           #{Enum.map_join(found, "\n", fn {path, fragment} -> "  #{path}: #{fragment}" end)}

           SC-005: identity is `ash_authentication`'s, entirely. Everything above
           is a second implementation of something the dependency already does,
           and the second one is the one that keeps working after
           `AshAuthentication.TokenResource.revoke_jti/4` runs -- which is how
           FR-030 and revoked access become no-ops with every test still green.

           If the library genuinely cannot express what is needed, that is a
           finding about the library and belongs in research.md. It is not
           answered by adding a case to this list.
           """
  end

  @tag subject: "Lagrange.Accounts.Token/identity-code-mint-randomness"
  test "identity code does not mint its own randomness" do
    identity_files =
      Path.wildcard(
        Path.join([
          @root,
          "packages",
          "lagrange_kernel",
          "lib",
          "lagrange",
          "accounts",
          "**",
          "*.ex"
        ])
      ) ++
        Path.wildcard(
          Path.join([@root, "packages", "lagrange_kernel", "lib", "lagrange", "accounts.ex"])
        ) ++
        Enum.filter(source_files("lagrange_web_kit"), fn path ->
          Path.basename(path) =~ ~r/auth|session|user/
        end)

    refute identity_files == [],
           "no identity source files found -- this assertion has nothing to check"

    for path <- Map.keys(@randomness_exceptions) do
      assert File.exists?(Path.join(@root, path)), "#{path} is excepted but no longer exists"
    end

    found =
      identity_files
      |> offenders(@handrolled_randomness)
      |> Enum.reject(fn {path, _fragment} -> Map.has_key?(@randomness_exceptions, path) end)

    assert found == [],
           """
           Identity code generates its own cryptographic material:

           #{Enum.map_join(found, "\n", fn {path, fragment} -> "  #{path}: #{fragment}" end)}

           A token built from raw randomness never reaches `Lagrange.Accounts.Token`,
           so `require_token_presence_for_authentication?` (T011b) cannot check it
           and revocation cannot revoke it. `AshAuthentication`'s
           `GenerateTokenChange` and the token resource are what this delegates to.
           """
  end

  @tag subject: "Lagrange.Accounts.Token/password-hashing-delegated-declaration-merely"
  test "password hashing is delegated by declaration, not merely absent" do
    # The searches above prove nothing is hashing by hand. They pass equally
    # well against a resource that hashes nothing at all, which would be a
    # different and worse defect. This is the positive half.
    user = Path.join(@root, "packages/lagrange_kernel/lib/lagrange/accounts/user.ex")

    assert File.read!(user) =~ "hash_provider AshAuthentication.BcryptProvider",
           """
           `Lagrange.Accounts.User` does not name a hash provider.

           SC-005 is "the dependency does it", not "nobody does it". Without a
           declared provider there is no evidence in this file that passwords are
           hashed at all.
           """
  end
end
