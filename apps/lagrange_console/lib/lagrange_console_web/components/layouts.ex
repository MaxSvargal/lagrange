defmodule LagrangeConsoleWeb.Layouts do
  @moduledoc "The console's root layout and the page frame with its header: pages, project switch, live mark."
  use LagrangeConsoleWeb, :html

  @pages [
    {"Overview", "/"},
    {"Machines", "/machines"},
    {"Changes", "/changes"},
    {"Gates", "/gates"},
    {"Waiting", "/waiting"},
    {"Spend", "/spend"},
    {"Delivery", "/delivery"},
    {"Metrics", "/metrics"}
  ]

  attr :page, :string, required: true
  attr :path, :string, required: true
  attr :project, :string, default: nil
  attr :projects, :list, default: []
  attr :waiting, :integer, default: nil
  attr :locale, :string, default: "en"
  attr :address, :any, default: nil
  slot :lead
  slot :inner_block, required: true

  def app(assigns) do
    assigns = assign(assigns, :pages, @pages)

    ~H"""
    <header>
      <div class="wrap bar">
        <div class="brand">
          <span class="dot" aria-hidden="true"></span>{gettext("Lagrange Console")}
        </div>
        <nav aria-label={gettext("Pages")}>
          <a
            :for={{name, href} <- @pages}
            href={href}
            aria-current={if(name == @page, do: "page")}
          >
            {page_name(name)}<span :if={name == "Waiting" and (@waiting || 0) > 0} class="n">{@waiting}</span>
          </a>
        </nav>
        <div class="spacer"></div>
        <form
          action={~p"/project"}
          method="post"
          class="seg switch"
          id="project"
          aria-label={gettext("Project")}
        >
          <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
          <input type="hidden" name="to" value={@path} />
          <button
            :for={choice <- [nil | @projects]}
            type="submit"
            name="project"
            value={choice || "all"}
            aria-pressed={to_string(choice == @project)}
          >
            {choice || gettext("all projects")}
          </button>
        </form>
        <span class="live"><i aria-hidden="true"></i>{gettext("live")}</span>
        <nav class="seg lang" aria-label={gettext("Language")}>
          <a
            :for={
              {locale, label, name} <- [
                {"en", "EN", gettext("English")},
                {"ru", "RU", gettext("Russian")}
              ]
            }
            href={LagrangeConsoleWeb.Locale.switch(@address || @path, locale)}
            lang={locale}
            aria-label={name}
            aria-current={if(locale == @locale, do: "true")}
          >{label}</a>
        </nav>
      </div>
    </header>
    <main class="wrap">
      <section data-page={String.downcase(@page)}>
        <p :for={lead <- @lead} class="lead">{render_slot(lead)}</p>
        {render_slot(@inner_block)}
      </section>
    </main>
    """
  end

  @doc "The page name of `page`, in the current language."
  @spec page_name(String.t()) :: String.t()
  def page_name("Overview"), do: gettext("Overview")
  def page_name("Machines"), do: gettext("Machines")
  def page_name("Changes"), do: gettext("Changes")
  def page_name("Gates"), do: gettext("Gates")
  def page_name("Waiting"), do: gettext("Waiting")
  def page_name("Spend"), do: gettext("Spend")
  def page_name("Delivery"), do: gettext("Delivery")
  def page_name("Metrics"), do: gettext("Metrics")

  def root(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html lang={assigns[:locale] || "en"}>
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <meta name="csrf-token" content={get_csrf_token()} />
        <title>{gettext("Lagrange Console")}</title>
        <link rel="stylesheet" href={~p"/assets/console.css"} />
        <script defer src={~p"/assets/phoenix/phoenix.min.js"}>
        </script>
        <script defer src={~p"/assets/live_view/phoenix_live_view.min.js"}>
        </script>
        <script defer src={~p"/assets/vendor/echarts.min.js"}>
        </script>
        <script defer src={~p"/assets/console.js"}>
        </script>
      </head>
      <body>
        {@inner_content}
      </body>
    </html>
    """
  end
end
