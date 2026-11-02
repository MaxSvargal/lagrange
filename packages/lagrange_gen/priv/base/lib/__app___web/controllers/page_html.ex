defmodule MyAppWeb.PageHTML do
  @moduledoc """
  The application's pages: each template beside this file is one page.
  """

  use MyAppWeb, :html

  embed_templates "page_html/*"
end
