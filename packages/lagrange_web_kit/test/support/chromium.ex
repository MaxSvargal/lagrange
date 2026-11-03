defmodule LagrangeWebKit.Chromium do
  @moduledoc """
  The headless Chromium the kit's `:playwright` tests open: the newest
  `chromium_headless_shell` in Playwright's machine-wide registry
  (`PLAYWRIGHT_BROWSERS_PATH`, or its default for the OS).
  """

  @doc "The binary's path, or nil when the registry holds none."
  @spec path(%{optional(String.t()) => String.t()}) :: Path.t() | nil
  def path(env \\ System.get_env()) do
    [
      registry(env),
      "chromium_headless_shell-*",
      "chrome-headless-shell-*",
      "chrome-headless-shell"
    ]
    |> Path.join()
    |> Path.wildcard()
    |> List.last()
  end

  defp registry(%{"PLAYWRIGHT_BROWSERS_PATH" => path}) when path not in ["", "0"], do: path

  defp registry(_env) do
    case :os.type() do
      {:unix, :darwin} -> Path.expand("~/Library/Caches/ms-playwright")
      _other -> Path.expand("~/.cache/ms-playwright")
    end
  end
end
