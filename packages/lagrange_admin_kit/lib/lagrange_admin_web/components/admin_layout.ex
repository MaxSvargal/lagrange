defmodule LagrangeAdminWeb.AdminLayout do
  @moduledoc """
  The signed-in admin shell, Backpex's app shell with the sidebar from
  `LagrangeAdminWeb.Pages`, and the step-up prompt. It holds no route
  references, so a screen using it does not recompile with the router.
  """
  @moduledoc tier: :public
  use Phoenix.Component

  import LagrangeAdminWeb.CoreComponents

  embed_templates("admin_layout/*")

  @doc """
  The step-up prompt a sensitive action opens without a fresh step-up
  (`LagrangeAdminWeb.ScreenGuard.ask_step_up/3`): the operator's passkey when
  they hold one, and a code when they have a TOTP secret. Its events go to the
  screen's guard hook.
  """
  attr(:step_up, :map, required: true)

  def step_up_prompt(assigns) do
    ~H"""
    <div
      id="step-up-prompt"
      class="modal modal-open"
      role="dialog"
      aria-labelledby="step-up-title"
      phx-hook=".StepUpPasskey"
    >
      <div class="modal-box">
        <h3 id="step-up-title" class="text-lg font-semibold">Confirm it is you</h3>
        <p class="py-2 text-base-content/70">
          {step_up_reason(@step_up)} You will not be asked again for 10 minutes.
        </p>
        <button
          :if={@step_up[:passkey?]}
          id="step-up-passkey"
          type="button"
          class="btn btn-primary w-full"
          phx-click="admin:step-up-passkey"
        >
          Use your passkey
        </button>
        <p
          :if={@step_up.error && @step_up[:code?] == false}
          id="step-up-error"
          class="text-error text-sm pt-2"
        >
          {@step_up.error}
        </p>
        <div :if={@step_up[:code?] == false} class="modal-action">
          <button type="button" class="btn btn-ghost" phx-click="admin:step-up-cancel">Cancel</button>
        </div>
        <form
          :if={@step_up[:code?] != false}
          phx-auto-recover="ignore"
          id="step-up-form"
          phx-submit="admin:step-up"
          class="space-y-3 pt-2"
        >
          <input
            type="text"
            name="totp_code"
            inputmode="numeric"
            autocomplete="one-time-code"
            pattern="[0-9]*"
            maxlength="6"
            class={["input w-full", @step_up.error && "input-error"]}
            aria-label="Code"
            placeholder="123456"
            autofocus={not @step_up[:passkey?]}
            required
          />
          <p :if={@step_up.error} id="step-up-error" class="text-error text-sm">{@step_up.error}</p>
          <div class="modal-action">
            <button type="button" class="btn btn-ghost" phx-click="admin:step-up-cancel">Cancel</button>
            <button type="submit" class="btn btn-primary">Confirm</button>
          </div>
        </form>
      </div>
      <script :type={Phoenix.LiveView.ColocatedHook} name=".StepUpPasskey">
        import hook from "@/js/passkey/get.js";
        export default hook;
      </script>
    </div>
    """
  end

  defp step_up_reason(%{passkey?: true, code?: false}), do: "This action needs your passkey."

  defp step_up_reason(%{passkey?: true}),
    do: "This action needs your passkey or a fresh code from your authenticator app."

  defp step_up_reason(_code_only),
    do: "This action needs a fresh code from your authenticator app."
end
