defmodule LagrangeWeb.AuthController do
  @moduledoc """
  Where `ash_authentication`'s strategy routes land after they succeed or fail.

  Hand-written rather than generated, because the generator that writes this
  file also decides where it goes, and it decided wrong twice. The contents below are the
  installer's, transplanted; only the module's location and the resource it
  names (`Lagrange.Accounts.User`, owned by `:lagrange_kernel`) are ours.
  """
  @moduledoc tier: :public
  use LagrangeWeb, :controller
  use AshAuthentication.Phoenix.Controller

  require Logger

  alias Lagrange.Accounts.ConfirmationLinkHandoff
  alias Lagrange.Accounts.Locale
  alias Lagrange.Accounts.PasswordReset
  alias Lagrange.Accounts.Telemetry
  alias LagrangeWeb.Auth.Door
  alias LagrangeWeb.Auth.Refusal
  alias LagrangeWeb.Auth.ResetForm
  alias LagrangeWeb.Auth.Throttle
  alias LagrangeWeb.IdentityAnnouncement

  # The address a registration in flight was started with.
  #
  # Written when an account is created and not yet confirmed, read by
  # the product's `Live.HomeLive`, and the ONLY reason the front door renders a
  # waiting panel rather than a composer. A key rather than a boolean because
  # the panel says the address back -- a person who mistypes finds out there or
  # not at all -- and a flag cannot say it.
  @pending "pending_identity"

  @doc "The session key a registration in flight lives under."
  def pending_key, do: @pending

  # The confirmation link, beside the address, when the registration left one in
  # `Lagrange.Accounts.ConfirmationLinkHandoff`. The session is the answer to the
  # one request that registered, so it reaches that browser and nobody else.
  @pending_link "pending_confirmation_link"

  @doc "The session key the on-screen confirmation link lives under."
  def pending_link_key, do: @pending_link

  @pending_unconfirmed "pending_unconfirmed"

  @doc """
  The session key set when the wait follows a sign-in to an unconfirmed
  address rather than a registration (`accounts/FR-025/S6`).
  """
  def pending_unconfirmed_key, do: @pending_unconfirmed

  # Registering admits nobody: the account exists, the session does not, and the
  # way in is the link that was mailed. So the register activity never reaches
  # `store_in_session/2`.
  #
  # Under `require_confirmed_with` the library answers a registration with
  # `failure/3` rather than here -- see the register clause below -- and this
  # clause is the belt to that brace: a registration that *is* reported as a
  # success still starts no session.
  def success(conn, {:password, :register}, user, _token) do
    wait_for_confirmation(conn, user && to_string(user.email))
  end

  # The passkey hook posts with `fetch`, so it is answered with where to go
  # rather than a redirect it would follow invisibly.
  def success(conn, {:passkey, :sign_in} = activity, user, _token) do
    Telemetry.session_started(user && user.id, activity)
    return_to = get_session(conn, :return_to) || ~p"/"

    conn
    |> delete_session(:return_to)
    |> delete_session("offer_passkey")
    |> store_in_session(user)
    |> Throttle.admitted(user && to_string(user.email))
    |> assign(:current_user, user)
    |> put_flash(:info, gettext("You are now signed in"))
    |> json(%{redirect: return_to})
  end

  def success(conn, activity, user, _token) do
    Telemetry.session_started(user && user.id, activity)
    announce_admission(activity, user)
    user = adopt_browser_locale(conn, activity, user)

    return_to = get_session(conn, :return_to) || ~p"/"

    message =
      case activity do
        {:confirm_new_user, :confirm} -> gettext("Your email address has now been confirmed")
        {:password, :reset} -> gettext("Your password has successfully been reset")
        _ -> gettext("You are now signed in")
      end

    conn
    |> delete_session(:return_to)
    |> offer_passkey(activity)
    |> store_in_session(user)
    |> Throttle.admitted(user && to_string(user.email))
    |> assign(:current_user, user)
    |> put_flash(:info, message)
    |> redirect(to: return_to)
  end

  # A password sign-in leads to the offer's notice; a confirmation to the
  # browser's own prompt alone (`web-shell/FR-437`).
  defp offer_passkey(conn, activity)
       when activity in [{:password, :sign_in}, {:confirm_new_user, :confirm}] do
    if Lagrange.Accounts.SignIn.method?(:passkey),
      do: put_session(conn, "offer_passkey", offer_mode(activity)),
      else: delete_session(conn, "offer_passkey")
  end

  defp offer_passkey(conn, _activity), do: delete_session(conn, "offer_passkey")

  defp offer_mode({:confirm_new_user, :confirm}), do: "native"
  defp offer_mode(_sign_in), do: true

  # The two arrivals that admit a visit a tab may be waiting for -- a confirmed
  # address, a completed reset -- tell that tab so. The announcement carries
  # only a destination, and nobody listening is the ordinary case.
  defp announce_admission(activity, %{email: email})
       when activity in [{:confirm_new_user, :confirm}, {:password, :reset}],
       do: IdentityAnnouncement.announce(to_string(email))

  defp announce_admission(_activity, _user), do: :ok

  # The browser's language becomes the person's once, on the request that
  # first confirms the account, by the mailed link or by completing a reset,
  # before they could have chosen one in settings, so it never overwrites a
  # choice. Later requests read the stored value (`accounts/FR-010`,
  # `accounts/FR-034`).
  #
  # Only `locale` is taken from the updated record: `user` carries the
  # session-token metadata `store_in_session/2` reads, and the update's
  # result does not. A failed write is logged and the sign-in goes on.
  defp adopt_browser_locale(conn, activity, %Lagrange.Accounts.User{} = user) do
    if first_confirmation?(activity, user) do
      locale = LagrangeWeb.Plugs.Locale.visitor_locale(conn)

      case Lagrange.Accounts.change_locale(user, locale, actor: user) do
        {:ok, updated} ->
          %{user | locale: updated.locale}

        {:error, error} ->
          Logger.warning("could not adopt the browser language: #{Exception.message(error)}")
          user
      end
    else
      user
    end
  end

  defp adopt_browser_locale(_conn, _activity, user), do: user

  defp first_confirmation?({:confirm_new_user, :confirm}, _user), do: true
  defp first_confirmation?(_activity, user), do: user.__metadata__[:first_confirmation?] == true

  # A registration refused for being unconfirmed worked: the library creates
  # the account before checking confirmation, so the row is committed.
  #
  # ⚠️ Dispatched on the activity and the reason searched, not matched: if the
  # library's error shapes change, a shape match could show a refused sign-in
  # as a welcome.
  #
  # The address comes from the params, as the error carries no record.
  def failure(conn, {:password, :register} = activity, reason) do
    address = get_in(conn.params, ["user", "email"])

    if unconfirmed?(reason) and is_binary(address) do
      Telemetry.session_refused(activity, :confirmation_required)
      wait_for_confirmation(conn, address)
    else
      refuse(conn, activity, reason)
    end
  end

  # ⚠️ The registration the front door actually makes arrives HERE, not above.
  #
  # The library's `RegisterForm` creates the account in the LiveView, then
  # redirects to `sign_in_with_token`, which the gate refuses; without this
  # clause the person lands on `/sign-in` with the refusal.
  #
  # An unconfirmed refusal here is always a registration: sign-in refuses an
  # unconfirmed address in `SignInPreparation` before minting a token. The
  # library verified the token first, so its subject is read back unverified.
  def failure(conn, {:password, :sign_in_with_token} = activity, reason) do
    case unconfirmed?(reason) && registered_address(conn.params["token"]) do
      address when is_binary(address) ->
        Telemetry.session_refused(activity, :confirmation_required)
        wait_for_confirmation(conn, address)

      _not_a_registration ->
        refuse(conn, activity, reason)
    end
  end

  # A sign-in with the right password for an address never confirmed
  # (`accounts/FR-017`, `accounts/FR-025/S6`): no session and no mail; the
  # front door waits and offers a new link on request (`accounts/FR-083`).
  def failure(conn, {:password, :sign_in} = activity, reason) do
    address = get_in(conn.params, ["user", "email"])

    with true <- Refusal.unconfirmed?(reason) and is_binary(address),
         {:ok, %Lagrange.Accounts.User{} = user} <-
           Lagrange.Accounts.get_user_by_email(address, authorize?: false) do
      Telemetry.session_refused(activity, :confirmation_required)

      wait_for_confirmation(conn, to_string(user.email), true)
    else
      _refused ->
        refuse(conn, activity, reason)
    end
  end

  # A confirmation link that was already followed, or has expired. Not
  # "Incorrect email or password": nobody typed either. The likeliest reason is
  # the person's own second click, and the account is confirmed by then.
  def failure(conn, {:confirm_new_user, :confirm} = activity, reason) do
    Telemetry.session_refused(activity, classify_failure(reason))

    Door.refuse(
      conn,
      "sign-in",
      gettext("This link has already been used or has expired. Sign in to continue.")
    )
  end

  def failure(conn, {:passkey, :sign_in} = activity, reason) do
    Telemetry.session_refused(activity, classify_failure(reason))

    conn
    |> put_status(:unauthorized)
    |> json(%{error: gettext("That passkey could not sign you in.")})
  end

  def failure(conn, activity, reason), do: refuse(conn, activity, reason)

  defp registered_address(token) when is_binary(token) do
    with {:ok, %{"sub" => subject}} <- AshAuthentication.Jwt.peek(token),
         {:ok, user} <-
           AshAuthentication.subject_to_user(subject, Lagrange.Accounts.User, authorize?: false) do
      to_string(user.email)
    else
      _unreadable -> nil
    end
  end

  defp registered_address(_no_token), do: nil

  defp wait_for_confirmation(conn, address, unconfirmed? \\ false) do
    conn
    |> put_session(@pending, address)
    |> put_session(@pending_unconfirmed, unconfirmed?)
    |> carry_confirmation_link(address)
    |> wait_at_door(address)
  end

  # The front door's panel says the waiting from the session; a sign-in page of
  # its own has only the flash.
  defp wait_at_door(conn, address) do
    if Door.page?(conn, "sign-in") do
      conn
      |> put_flash(
        :info,
        gettext("Check %{address} for the link that confirms it.", address: address)
      )
      |> redirect(to: "/sign-in")
    else
      redirect(conn, to: ~p"/")
    end
  end

  # Taken whatever the flag says. The sender is the one gate, and a
  # second check here would hide a sender that holds links with the flag off,
  # which is what `accounts/FR-019/S2` exists to see.
  defp carry_confirmation_link(conn, address) do
    case ConfirmationLinkHandoff.take(address) do
      {:ok, url} -> put_session(conn, @pending_link, url)
      :error -> delete_session(conn, @pending_link)
    end
  end

  defp refuse(conn, activity, reason) do
    # The *class* of failure, never the message and never what was
    # typed. `classify_failure/1` is a total function so an unrecognised error
    # still produces an event -- a refusal that emitted nothing would be
    # indistinguishable from nobody having tried, which is `FR-061`'s exact
    # prohibition.
    Telemetry.session_refused(activity, classify_failure(reason))

    answer(conn, activity, refusal(reason))
  end

  # A reset is refused on its own page, which carries the token; every other
  # refusal goes back to the front door's form, with the address kept.
  defp answer(conn, {:password, :reset}, message) do
    conn
    |> put_flash(:error, message)
    |> redirect(to: ~p"/password-reset/#{conn.params["user"]["reset_token"] || ""}")
  end

  defp answer(conn, activity, message) do
    address = get_in(conn.params, ["user", "email"])

    conn
    |> then(&if(is_binary(address), do: put_flash(&1, :identity_email, address), else: &1))
    |> Door.refuse(identity_form(activity), message)
  end

  defp identity_form({_strategy, :register}), do: "register"
  defp identity_form(_activity), do: "sign-in"

  defp refusal(%AshAuthentication.Errors.AuthenticationFailed{
         caused_by: %Ash.Error.Forbidden{
           errors: [%AshAuthentication.Errors.CannotConfirmUnconfirmedUser{}]
         }
       }) do
    gettext(
      "You have already signed in another way, but have not confirmed your account. Confirm it with the link we sent you, or by resetting your password."
    )
  end

  defp refusal(%AshAuthentication.Errors.AuthenticationFailed{
         caused_by: %AshAuthentication.Errors.ConfirmationRequired{}
       }) do
    gettext(
      "An account with this email already exists. We have sent a link to that address: confirm it to finish linking this provider to your account."
    )
  end

  defp refusal(reason) do
    if unconfirmed?(reason) do
      gettext(
        "This address has not been confirmed yet. Follow the link we sent to it, or reset your password to confirm it that way."
      )
    else
      Refusal.sentence(reason)
    end
  end

  @doc "The old identity addresses, which now lead to the front door's panel."
  def front_door(conn, _params) do
    form =
      case conn.request_path do
        "/register" -> "register"
        "/reset" -> "reset"
        _sign_in -> "sign-in"
      end

    redirect(conn, to: ~p"/?identity=#{form}")
  end

  @doc """
  The reset request posted without JavaScript; see `LagrangeWeb.Auth.ResetForm`.
  `LagrangeWeb.Auth.Throttle` has counted it by the time it arrives.
  """
  def request_reset(conn, params) do
    address = get_in(params, ["user", "email"]) || ""

    case PasswordReset.request(address, conn.assigns[:locale] || Locale.default()) do
      :ok ->
        conn
        |> put_flash(:info, ResetForm.outcome_message(:ok))
        |> redirect(to: Door.path(conn, "sign-in"))

      refused ->
        conn
        |> put_flash(:identity_email, address)
        |> Door.refuse("reset", ResetForm.outcome_message(refused))
    end
  end

  def sign_out(conn, _params) do
    return_to = get_session(conn, :return_to) || ~p"/"
    user = conn.assigns[:current_user]

    # Emitted before `clear_session/2`, which is what takes the user
    # off the connection.
    Telemetry.session_ended(user && user.id)
    ended_binding(user, get_session(conn, "tenant_id"))

    conn
    |> LagrangeWeb.TenantSession.unbind()
    # ⚠️ `:lagrange_kernel`, the app whose `ash_domains` hold `Lagrange.Accounts`.
    #
    # `clear_session/2` resolves the resources whose tokens it must revoke from
    # `Application.get_env(otp_app, :ash_domains)`. Under any other app that list
    # names no authenticated resource (see the product's `Router`), so this
    # call would drop the cookie and revoke **nothing**: the JWT it discarded
    # would stay valid in `Lagrange.Accounts.Token` for its full lifetime. Nothing
    # fails, because the browser has already forgotten the token -- the defect
    # is only visible to someone holding a copy of it.
    |> clear_session(:lagrange_kernel)
    |> put_flash(:info, gettext("You are now signed out"))
    |> redirect(to: return_to)
  end

  defp ended_binding(nil, _tenant_id), do: :ok
  defp ended_binding(_user, nil), do: :ok
  defp ended_binding(user, tenant_id), do: Telemetry.binding_ended(user.id, tenant_id, :sign_out)

  # Whether a refusal was for an unconfirmed address, at any depth. Searched
  # rather than matched for the reason the register clause gives.
  defp unconfirmed?(%AshAuthentication.Errors.UnconfirmedUser{}), do: true

  defp unconfirmed?(%_{} = error) do
    [:caused_by, :errors]
    |> Enum.flat_map(fn key -> error |> Map.get(key) |> List.wrap() end)
    |> Enum.any?(&unconfirmed?/1)
  end

  defp unconfirmed?(_other), do: false

  # Named classes, so refusals can be grouped and alerted on. Deliberately
  # coarse: the metadata's job is to say what kind of thing happened, and a
  # class per error struct would be a second copy of the library's error module
  # list that drifts as it changes.
  defp classify_failure(%AshAuthentication.Errors.AuthenticationFailed{caused_by: caused_by}),
    do: classify_failure(caused_by)

  defp classify_failure(%AshAuthentication.Errors.ConfirmationRequired{}),
    do: :confirmation_required

  defp classify_failure(%AshAuthentication.Errors.CannotConfirmUnconfirmedUser{}),
    do: :confirmation_required

  defp classify_failure(%AshAuthentication.Errors.UnconfirmedUser{}),
    do: :confirmation_required

  defp classify_failure(%Ash.Error.Forbidden{errors: [error | _]}), do: classify_failure(error)
  defp classify_failure(%Ash.Error.Invalid{}), do: :invalid_submission

  # ⚠️ Total on purpose. An unclassified reason is still a refusal, and a
  # refusal that emits nothing is the failure mode FR-061 names.
  defp classify_failure(_other), do: :authentication_failed
end
