defmodule LagrangeWeb.Shell.Hooks do
  @moduledoc """
  The shell's live hooks behind one `on_mount` module (`platform/FR-062`),
  listed in this order:

    * `:sandbox` - the browser test's database allowance; a no-op outside
      `:test`. First, before any hook reads the database.
    * `:member` - the signed-in person, refusing a missing one. After
      `{AshAuthentication.Phoenix.LiveSession, {:set_otp_app, otp_app}}`.
    * `:tenant` - the bound organization's scope, the membership watch, the
      bound session's idle limit and end (`LagrangeWeb.Live.SessionHook`) and
      the passkey offer. After `:member`.
    * `:locale` - the person's language, then the new-version notice
      (`LagrangeWeb.Live.NewVersionHook`). Last.
    * `:identity` - for AshAuthentication's routes, which keep one hook per
      module: `:sandbox`, the library's two hooks, then `:locale`. Passed as
      `on_mount_prepend:`; the library's own copies run again after it.

  `session/1` is the session `:tenant` reads, for the live session's
  `session:` option.
  """
  @moduledoc tier: :public

  @sandbox? Application.compile_env(:lagrange_web_kit, :sql_sandbox, false)

  @stages %{
    sandbox: if(@sandbox?, do: [{LagrangeWeb.Live.SandboxHook, :default}], else: []),
    member: [
      {LagrangeWeb.LiveUserAuth, :current_user},
      {LagrangeWeb.LiveUserAuth, :live_user_required}
    ],
    tenant: [
      {LagrangeWeb.Live.ScopeHook, :default},
      {LagrangeWeb.Live.MembershipHook, :default},
      {LagrangeWeb.Live.SessionHook, :default},
      {LagrangeWeb.Live.PasskeyOffer, :default}
    ],
    locale: [{LagrangeWeb.Live.LocaleHook, :default}, {LagrangeWeb.Live.NewVersionHook, :default}]
  }

  @stages Map.put(
            @stages,
            :identity,
            @stages.sandbox ++
              [
                {AshAuthentication.Phoenix.Router.OnLiveViewMount, :default},
                {AshAuthentication.Phoenix.LiveSession, :default}
              ] ++ @stages.locale
          )

  def session(conn) do
    Enum.reduce(hooks(:tenant), %{}, fn {hook, _arg}, session ->
      Code.ensure_loaded(hook)

      if function_exported?(hook, :session, 1),
        do: Map.merge(session, hook.session(conn)),
        else: session
    end)
  end

  @doc "The `{module, argument}` hooks `stage` runs, in order."
  def hooks(stage), do: Map.fetch!(@stages, stage)

  def on_mount(stage, params, session, socket) do
    Enum.reduce_while(hooks(stage), {:cont, socket}, fn {hook, arg}, {:cont, socket} ->
      case hook.on_mount(arg, params, session, socket) do
        {:cont, socket} -> {:cont, {:cont, socket}}
        halted -> {:halt, halted}
      end
    end)
  end
end
