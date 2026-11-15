defmodule LagrangeWeb.Shell.UI.GuidePanel do
  @moduledoc """
  A guide panel: a `popover="manual"` dialog that floats over one region of
  the page and leaves the page live.

  It is in the top layer with no backdrop and no light dismiss, so the page
  behind it answers every click. Render it only while it is open: the hook
  shows it on mount and `phx-remove` plays its exit.

  ## Example

      <.guide_panel id="tour" kind="build" title="Ready to build" region="canvas"
        on-close="guide_close" on-mute="guide_tick">
        The design is complete.
        <:actions><.button phx-click="build">Build the app</.button></:actions>
      </.guide_panel>

  A control inside it carrying `data-guide-points-at="<dom id>"` marks that
  element with `data-guide-target` while it is hovered or focused.
  """
  @moduledoc tier: :internal, facade: LagrangeWeb.Shell.UI
  use LagrangeWeb.Shell.UI, :component
  use Gettext, backend: LagrangeWeb.Gettext

  # `--ax-motion-guide`, in milliseconds: how long `phx-remove` holds the element.
  @exit_ms 560

  attr :id, :string, required: true
  attr :kind, :string, required: true, doc: "What the panel is about, as `data-kind`"
  attr :title, :string, required: true
  attr :placement, :string, values: ~w(center low), default: "center"
  attr :"opened-by", :string, values: ~w(self press), default: "self"
  attr :"guide-key", :string, default: nil, doc: "The decision this panel is for"
  attr :region, :string, default: nil, doc: "The id of the element it floats over"
  attr :muted, :boolean, default: false, doc: "Whether \"Don't show again\" is ticked"

  attr :mutable, :boolean,
    default: true,
    doc: "Whether the panel offers \"Don't show again\""

  attr :"on-close", :any, default: nil, doc: "The close control's `phx-click`"
  attr :"on-mute", :any, default: nil, doc: "The tick's `phx-click`"
  attr :class, :string, default: nil
  attr :rest, :global
  slot :inner_block, required: true
  slot :illustration, doc: "Decorative art beside the body; a sheet drops it"
  slot :actions
  slot :mute_note, doc: "What \"Don't show again\" hides and where it is switched back on"

  def guide_panel(assigns) do
    assigns = assign(assigns, :exit_ms, @exit_ms)

    ~H"""
    <div
      id={@id}
      popover="manual"
      role="dialog"
      aria-labelledby={"#{@id}-title"}
      data-component="guide-panel"
      data-kind={@kind}
      data-placement={@placement}
      data-opened-by={assigns[:"opened-by"]}
      data-guide-key={assigns[:"guide-key"]}
      data-region={@region}
      phx-hook=".GuidePanel"
      phx-mounted={JS.ignore_attributes(["style", "data-sheet"])}
      phx-remove={JS.transition({"ax-guide-exit", "", ""}, time: @exit_ms)}
      data-illustrated={@illustration != []}
      class={
        classes([
          "group ax-guide-enter rounded-panel p-0 text-popover-foreground",
          @class
        ])
      }
      {@rest}
    >
      <div data-part="guide-frame">
        <div
          :if={@illustration != []}
          data-part="guide-illustration"
          class="relative flex shrink-0 items-center justify-center bg-canvas px-ax-300 py-ax-400 group-data-[sheet]:hidden"
        >
          {render_slot(@illustration)}
        </div>
        <div data-part="guide-main" class="flex min-w-0 flex-1 flex-col">
          <header class="flex items-start justify-between gap-ax-200 px-ax-300 pt-ax-300">
            <h2
              id={"#{@id}-title"}
              data-part="guide-title"
              class="text-lg font-semibold leading-snug tracking-tight"
            >
              {@title}
            </h2>
            <button
              type="button"
              data-part="guide-close"
              aria-label={gettext("Close")}
              phx-click={assigns[:"on-close"]}
              class="-m-1 inline-flex size-7 shrink-0 items-center justify-center rounded-md text-muted-foreground ax-focus hover:bg-accent hover:text-accent-foreground"
            >
              <.icon name="lucide-x" class="size-4" />
            </button>
          </header>
          <div
            data-part="guide-body"
            class="flex min-h-0 flex-1 flex-col gap-ax-200 px-ax-300 pt-ax-200 text-sm leading-relaxed"
          >
            {render_slot(@inner_block)}
          </div>
          <footer
            data-part="guide-footer"
            class="flex flex-col gap-ax-200 px-ax-300 pb-ax-300 pt-ax-300"
          >
            <div
              :if={@actions != []}
              data-part="guide-actions"
              class="flex min-w-0 flex-wrap items-center justify-end gap-ax-100"
            >
              {render_slot(@actions)}
            </div>
            <div
              :if={@mutable}
              data-part="guide-mute-row"
              class="flex flex-wrap items-center gap-x-ax-150 gap-y-ax-50"
            >
              <label class="group/mute flex shrink-0 cursor-pointer select-none items-center gap-ax-100 whitespace-nowrap text-xs text-muted-foreground transition-colors hover:text-foreground">
                <span class="relative inline-flex size-4 shrink-0 items-center justify-center">
                  <input
                    type="checkbox"
                    id={"#{@id}-mute"}
                    data-part="guide-mute"
                    checked={@muted}
                    phx-click={assigns[:"on-mute"]}
                    class="peer absolute inset-0 m-0 size-full cursor-pointer appearance-none rounded-sm border border-foreground/25 bg-background transition-[background-color,border-color,box-shadow] duration-state ax-focus group-hover/mute:border-foreground/50 checked:border-foreground checked:bg-foreground"
                  />
                  <.icon
                    name="lucide-check"
                    class="pointer-events-none relative hidden size-3 text-background peer-checked:block"
                  />
                </span>
                {gettext("Don't show again")}
              </label>
              <p
                :if={@mute_note != []}
                data-part="guide-mute-note"
                class="text-[11px] leading-4 text-muted-foreground/70"
              >
                {render_slot(@mute_note)}
              </p>
            </div>
          </footer>
        </div>
      </div>
    </div>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".GuidePanel">
      const mark = (id) => {
        for (const el of document.querySelectorAll("[data-guide-target]")) el.removeAttribute("data-guide-target")
        if (id) document.getElementById(id)?.setAttribute("data-guide-target", "")
      }
      const pointed = (event) => mark(event.target.closest?.("[data-guide-points-at]")?.dataset.guidePointsAt)
      export default {
        mounted() {
          const el = this.el
          const region = document.getElementById(el.dataset.region) || document.documentElement
          this.place = () => {
            const box = region.getBoundingClientRect()
            const set = (name, px) => el.style.setProperty(`--guide-region-${name}`, `${px}px`)
            set("left", box.left)
            set("top", box.top)
            set("width", box.width)
            set("height", box.height)
            set("below", window.innerHeight - box.bottom)
            el.removeAttribute("data-sheet")
            el.toggleAttribute("data-sheet", region.offsetWidth <= el.offsetWidth)
          }
          const moving = () => document.getAnimations().some((animation) => animation.effect?.target?.contains(region))
          this.follow = (event) => {
            if (this.frame || !event.target.contains(region)) return
            const tick = () => {
              this.place()
              this.frame = moving() ? requestAnimationFrame(tick) : null
            }
            this.frame = requestAnimationFrame(tick)
          }
          this.escape = (event) => {
            if (event.key === "Escape" && el.contains(document.activeElement)) el.querySelector("[data-part=guide-close]").click()
          }
          el.showPopover()
          this.place()
          this.sized = new ResizeObserver(this.place)
          this.sized.observe(region)
          window.addEventListener("resize", this.place)
          document.addEventListener("transitionrun", this.follow)
          document.addEventListener("animationstart", this.follow)
          document.addEventListener("keydown", this.escape)
          el.addEventListener("pointerover", pointed)
          el.addEventListener("focusin", pointed)
          el.addEventListener("pointerleave", () => mark())
          el.addEventListener("focusout", () => mark())
          this.shown = `${el.dataset.kind}:${el.dataset.guideKey}:${el.dataset.step}`
          this.dismiss = () => {
            this.dismissed = true
            if (el.matches(":popover-open")) el.hidePopover()
            mark()
          }
          el.addEventListener("submit", (event) => {
            if (!event.target.closest("[data-keeps-open]")) this.dismiss()
          })
          el.addEventListener("click", (event) => {
            if (event.target.closest("[data-part=guide-actions] button:not([type=submit])")) this.dismiss()
          })
          if (el.dataset.openedBy === "press") el.querySelector("[data-part=guide-body] :is(input:not([type=hidden]), button, select, textarea, a[href])")?.focus()
        },
        updated() {
          const shown = `${this.el.dataset.kind}:${this.el.dataset.guideKey}:${this.el.dataset.step}`
          if (shown !== this.shown || this.el.querySelector("[data-part=gate-error]")) this.dismissed = false
          this.shown = shown
          if (!this.dismissed && !this.el.matches(":popover-open")) this.el.showPopover()
          this.place()
        },
        destroyed() {
          this.sized.disconnect()
          window.removeEventListener("resize", this.place)
          document.removeEventListener("transitionrun", this.follow)
          document.removeEventListener("animationstart", this.follow)
          cancelAnimationFrame(this.frame)
          document.removeEventListener("keydown", this.escape)
          mark()
        }
      }
    </script>
    """
  end
end
