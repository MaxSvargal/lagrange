defmodule LagrangeConsoleWeb.Layouts do
  @moduledoc "The console's root layout."
  use LagrangeConsoleWeb, :html

  def root(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html lang="en">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <meta name="csrf-token" content={get_csrf_token()} />
        <title>Lagrange Console</title>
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
