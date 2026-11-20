defmodule LagrangeGen.Bind.Accounts do
  @moduledoc """
  Binds the email and password forms drawn in a template to the generated
  accounts (`platform/FR-312`): sign-in posts to `/sign-in`, sign-up to
  `/sign-up`, the email keeps what was typed, the refusal shows above the form
  it answers, and every input sign-up adds becomes a field of registration.
  Tabs, layout and copy stay as drawn.
  """
  @moduledoc tier: :public

  alias LagrangeGen.Bind

  @controls_not_fields ~w(submit button reset image checkbox radio)
  @reserved ~w(id email password password_confirmation hashed_password role roles admin is_admin
               tenant tenant_id confirmed_at inserted_at updated_at)

  @type bound :: %{
          sign_in: pos_integer() | nil,
          sign_up: pos_integer() | nil,
          fields: [String.t()]
        }

  @doc """
  `template` with its account forms bound, which form is which, the fields
  sign-up adds and the notices to show. A template with no form holding an
  email and a password binds nothing.
  """
  @spec bind(String.t()) :: {:ok, String.t(), bound(), [String.t()]} | {:error, String.t()}
  def bind(template) do
    case template |> Bind.forms() |> Enum.flat_map(&account/1) |> roles() do
      [] ->
        {:error, "the template has no form with an email and a password input"}

      accounts ->
        {edits, fields, notices} =
          accounts
          |> Enum.map(&edits(template, &1))
          |> Enum.reduce({[], [], []}, fn {e, f, n}, {es, fs, ns} ->
            {es ++ e, fs ++ f, ns ++ n}
          end)

        bound = %{
          sign_in: Enum.find_value(accounts, &(&1.role == :sign_in && &1.form.index)),
          sign_up: Enum.find_value(accounts, &(&1.role == :sign_up && &1.form.index)),
          fields: Enum.uniq(fields)
        }

        {:ok, Bind.apply_edits(template, edits), bound, notices}
    end
  end

  defp account(form) do
    visible = Enum.reject(form.controls, &(&1.type == "hidden"))
    email = Enum.find(visible, &email?/1)
    passwords = Enum.filter(visible, &(&1.type == "password"))

    if email && passwords != [] do
      extra = Enum.reject(visible -- [email | passwords], &(&1.type in @controls_not_fields))
      [%{form: form, email: email, password: hd(passwords), extra: extra, more: tl(passwords)}]
    else
      []
    end
  end

  defp email?(control),
    do:
      control.type == "email" or Bind.key(control.name) == "email" or
        words(control.label) == "email"

  defp roles([one]), do: [Map.put(one, :role, if(up?(one), do: :sign_up, else: :sign_in))]

  defp roles(accounts) do
    up = Enum.find(accounts, List.last(accounts), &up?/1)
    Enum.map(accounts, &Map.put(&1, :role, if(&1 == up, do: :sign_up, else: :sign_in)))
  end

  defp up?(account),
    do:
      account.more != [] or account.form.text =~ ~r/sign.?up|register|create/i or
        (account.extra != [] and not (account.form.text =~ ~r/sign.?in|log.?in/i))

  defp edits(template, account) do
    %{form: form, role: role} = account
    {kept, reserved} = registered(account)
    account = %{account | extra: kept}
    fields = Enum.map(kept, &field/1)

    email =
      account.email
      |> then(&{&1.at, byte_size(&1.text), &1.text})
      |> rename("email")
      |> valued()

    pairs = [{"password", account.password} | Enum.zip(fields, account.extra)]

    edits = [
      {form.at, byte_size(form.text),
       errors(template, role, indent(template, form.at)) <> opening(template, form, role)},
      email | Bind.renamed(pairs)
    ]

    {edits, fields, notices(account, fields) ++ Enum.map(reserved, &reserved_notice/1)}
  end

  defp registered(%{role: :sign_up, extra: extra}),
    do: Enum.split_with(extra, &(field(&1) not in @reserved))

  defp registered(_sign_in), do: {[], []}

  defp reserved_notice(control),
    do:
      "line #{control.line}: #{control.label || control.name} was left as drawn; #{field(control)} is the account's own"

  defp opening(template, form, role) do
    open =
      Regex.replace(
        ~r/\s(?:action|method|phx-submit)\s*=\s*(?:"[^"]*"|'[^']*'|\{[^}]*\})/,
        form.text,
        ""
      )
      |> String.replace(~r/\A<(\.?form)/, ~s(<\\1 method="post" action="#{path(role)}"),
        global: false
      )

    csrf =
      if "_csrf_token" in form.hidden,
        do: "",
        else:
          "\n" <>
            indent(template, form.at) <>
            ~s|  <input type="hidden" name="_csrf_token" value={Plug.CSRFProtection.get_csrf_token()} />|

    open <> csrf
  end

  defp notices(account, fields) do
    Enum.map(
      account.more,
      &"line #{&1.line}: the second password input #{&1.name || "(unnamed)"} was left as drawn; registration takes one password"
    ) ++
      Enum.map(Enum.zip(fields, account.extra), fn {field, control} ->
        "line #{control.line}: #{control.label || control.name} is registered as #{field}"
      end)
  end

  defp rename({at, length, text}, field) do
    [{^at, ^length, renamed}] =
      Bind.renamed([{field, %{at: at, text: text, name: nil, tag: "input"}}])

    {at, length, renamed}
  end

  defp valued({at, length, text}) do
    if Bind.attribute(text, "value"),
      do: {at, length, text},
      else:
        {at, length,
         String.replace(text, ~r/\s*\/?>\z/, ~s( value={assigns[:email]}\\0), global: false)}
  end

  defp field(control) do
    [words(control.label), words(Bind.key(control.name))]
    |> Enum.map(&(&1 |> String.replace(~r/[^a-z0-9]+/, "_") |> String.trim("_")))
    |> Enum.find(&(&1 =~ ~r/\A[a-z]/))
    |> Kernel.||("field_#{control.line}")
  end

  defp path(:sign_in), do: "/sign-in"
  defp path(:sign_up), do: "/sign-up"

  defp errors(template, role, indent) do
    if template =~ "assigns[:form] == :#{role}",
      do: "",
      else:
        ~s|<div data-generated="errors" :if={assigns[:form] == :#{role} and assigns[:errors] not in [nil, []]}>| <>
          ~s|<p :for={message <- assigns[:errors]}>{message}</p></div>\n| <> indent
  end

  defp words(nil), do: ""

  defp words(text),
    do: text |> String.downcase() |> String.replace(~r/[^\p{L}\p{N}]+/u, " ") |> String.trim()

  defp indent(template, at),
    do:
      template
      |> binary_part(0, at)
      |> String.split("\n")
      |> List.last()
      |> then(&hd(Regex.run(~r/\A\s*/, &1)))
end
