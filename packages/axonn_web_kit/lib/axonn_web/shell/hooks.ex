defmodule AxonnWeb.Shell.Hooks do
  @moduledoc """
  The shell's live hooks behind one `on_mount` module (`platform/FR-062`),
  listed in this order:

    * `:sandbox` - the browser test's database allowance; a no-op outside
      `:test`. First, before any hook reads the database.
    * `:member` - the signed-in person, refusing a missing one. After
      `{AshAuthentication.Phoenix.LiveSession, {:set_otp_app, otp_app}}`.
    * `:tenant` - the bound organization's scope, the membership watch and the
      passkey offer. After `:member`.
    * `:locale` - the person's language, then the new-version notice
      (`AxonnWeb.Live.NewVersionHook`). Last.
    * `:identity` - for AshAuthentication's routes, which keep one hook per
      module: `:sandbox`, the library's two hooks, then `:locale`. Passed as
      `on_mount_prepend:`; the library's own copies run again after it.

  `session/1` is the session `:tenant` reads, for the live session's
  `session:` option.
  """

  @sandbox? Application.compile_env(:axonn_web, :sql_sandbox, false)

  @stages %{
    sandbox: if(@sandbox?, do: [{AxonnWeb.Live.SandboxHook, :default}], else: []),
    member: [{AxonnWeb.LiveUserAuth, :current_user}, {AxonnWeb.LiveUserAuth, :live_user_required}],
    tenant: [
      {AxonnWeb.Live.ScopeHook, :default},
      {AxonnWeb.Live.MembershipHook, :default},
      {AxonnWeb.Live.PasskeyOffer, :default}
    ],
    locale: [{AxonnWeb.Live.LocaleHook, :default}, {AxonnWeb.Live.NewVersionHook, :default}]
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
