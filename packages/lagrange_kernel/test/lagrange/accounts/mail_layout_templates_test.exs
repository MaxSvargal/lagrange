defmodule Lagrange.Accounts.MailLayoutTemplatesTest do
  @moduledoc """
  `Lagrange.Accounts.MailLayout`: a product's stored template replaces the
  built-in frame, and a missing or bad one never stops a mail.
  """
  use ExUnit.Case, async: false
  # guards: BUG-159, system mails were not in the site's style

  alias Lagrange.Accounts.MailLayout
  alias Swoosh.Email

  defmodule Stored do
    def fetch(:ru), do: {:ok, "<p>{{title}}|{{body}}|{{action_url}}|{{missing}}</p>"}
    def fetch(:en), do: {:ok, "no body here"}
    def fetch(_other), do: :none
  end

  defmodule Broken do
    def fetch(_locale), do: raise("boom")
  end

  setup do
    on_exit(fn -> Application.delete_env(:lagrange_kernel, :mail_templates) end)
  end

  defp framed(locale) do
    Email.new(to: "person@example.test")
    |> MailLayout.put(locale, "T", "<p>B</p>", {"Open", "https://example.test/x"})
  end

  @tag subject: "Lagrange.Accounts.MailLayout/stored-template-replaces-the-frame"
  test "a stored template is filled with the mail's parts" do
    Application.put_env(:lagrange_kernel, :mail_templates, Stored)

    assert framed(:ru).html_body == "<p>T|<p>B</p>|https://example.test/x|</p>"
  end

  @tag subject: "Lagrange.Accounts.MailLayout/bad-template-falls-back"
  test "a template without a body, a missing one and a raising provider use the built-in frame" do
    for provider <- [Stored, Broken], locale <- [:en, :de] do
      Application.put_env(:lagrange_kernel, :mail_templates, provider)
      assert framed(locale).html_body =~ "<h1"
    end
  end

  @tag subject: "Lagrange.Accounts.MailLayout/default-template-renders-itself"
  test "the default template, rendered, is the frame" do
    html = MailLayout.render(MailLayout.default_template(), :en, "T", "<p>B</p>", nil)

    assert html =~ ~s(<html lang="en">)
    refute html =~ "{{"
  end
end
