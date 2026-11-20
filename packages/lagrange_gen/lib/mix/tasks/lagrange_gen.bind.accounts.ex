if Code.ensure_loaded?(Igniter.Mix.Task) do
  defmodule Mix.Tasks.LagrangeGen.Bind.Accounts do
    use Boundary, classify_to: LagrangeGen

    @example "mix lagrange_gen.bind.accounts --template lib/my_app_web/components/design/sign_in/main.html.heex"
    @moduledoc """
    Binds the drawn email and password forms to the accounts
    `lagrange_gen.gen.accounts` made (`platform/FR-312`): sign-in posts to
    `/sign-in`, sign-up to `/sign-up`, and the sign-in and sign-up pages render
    the drawn template, so a refusal shows in its place with the email kept.
    Every other input of sign-up becomes an attribute registration accepts,
    added to the user with its migration when missing. Tabs, layout and copy
    stay as drawn.

    ```bash
    #{@example}
    ```
    """
    @shortdoc "Binds drawn sign-in and sign-up forms to the accounts"

    use Igniter.Mix.Task

    alias LagrangeGen.Bind.Accounts

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{
        group: :lagrange_gen,
        example: @example,
        schema: [template: :string],
        required: [:template]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      path = igniter.args.options[:template]
      web = LagrangeGen.web_dir(igniter)
      html = web <> "/controllers/auth_html.ex"
      controller = web <> "/controllers/auth_controller.ex"
      user = "lib/#{LagrangeGen.app(igniter)}/accounts/user.ex"

      igniter =
        Enum.reduce(
          [path, html, controller, user],
          igniter,
          &Igniter.include_existing_file(&2, &1)
        )

      with {:ok, template} <- content(igniter, path),
           {:ok, _html} <- content(igniter, html),
           {:ok, bound, found, notices} <- Accounts.bind(template) do
        igniter
        |> Igniter.update_file(path, &Rewrite.Source.update(&1, :content, bound))
        |> rendered(html, component(igniter, path), found)
        |> registered(controller, user, found.fields)
        |> then(
          &Enum.reduce(notices, &1, fn notice, igniter -> Igniter.add_notice(igniter, notice) end)
        )
      else
        {:error, issue} -> Igniter.add_issue(igniter, issue)
      end
    end

    defp content(igniter, path) do
      case Rewrite.source(igniter.rewrite, path) do
        {:ok, source} ->
          {:ok, Rewrite.Source.get(source, :content)}

        _missing ->
          {:error,
           "#{path} does not exist; generate the accounts with lagrange_gen.gen.accounts first"}
      end
    end

    defp component(igniter, path) do
      web = inspect(LagrangeGen.web(igniter))

      case Regex.run(
             ~r{components/design/([^/]+)/([^/.]+)\.html\.heex\z|/(\w+)_html/([^/.]+)\.html\.heex\z},
             path
           ) do
        [_match, page, slug] -> "#{web}.Components.Design.#{slug}_#{page}"
        [_match, "", "", view, page] -> "#{web}.#{Macro.camelize(view)}HTML.#{page}"
        nil -> nil
      end
    end

    defp rendered(igniter, html, nil, _found),
      do:
        Igniter.add_notice(
          igniter,
          "#{html} was left as it was; render the drawn template from sign_in/1 and sign_up/1"
        )

    defp rendered(igniter, html, component, found) do
      Igniter.update_file(igniter, html, fn source ->
        Rewrite.Source.update(source, :content, fn content ->
          Enum.reduce([:sign_in, :sign_up], content, fn role, content ->
            if found[role],
              do:
                Regex.replace(
                  ~r/  def #{role}\(assigns\) do\n    ~H"""\n.*?\n    """\n  end/s,
                  content,
                  "  def #{role}(assigns) do\n    ~H\"\"\"\n    <#{component} {assigns} form={:#{role}} />\n    \"\"\"\n  end",
                  global: false
                ),
              else: content
          end)
        end)
      end)
    end

    defp registered(igniter, _controller, _user, []), do: igniter

    defp registered(igniter, controller, user, fields) do
      register =
        ~s|Strategy.action(strategy(), :register, %{"email" => email, "password" => password})|

      taken =
        ~s|Strategy.action(\n             strategy(),\n             :register,\n             | <>
          ~s|params \|> Map.take(#{inspect(fields)}) \|> Map.merge(%{"email" => email, "password" => password})\n           )|

      igniter
      |> Igniter.update_file(controller, fn source ->
        Rewrite.Source.update(source, :content, &String.replace(&1, register, taken))
      end)
      |> Igniter.update_file(user, fn source ->
        Rewrite.Source.update(source, :content, &attributes(&1, fields))
      end)
      |> LagrangeGen.codegen("registration_#{Enum.join(fields, "_")}")
    end

    defp attributes(content, fields) do
      missing = Enum.reject(fields, &(content =~ ~r/attribute :#{&1}\b/))

      register =
        ~r/(create :register_with_password do\n      description "[^"]*"\n)(      accept \[([^\]]*)\]\n)?/

      content
      |> String.replace(
        "    create_timestamp :inserted_at\n",
        Enum.map_join(missing, &"    attribute :#{&1}, :string, public?: true\n") <>
          "    create_timestamp :inserted_at\n",
        global: false
      )
      |> then(fn content ->
        Regex.replace(
          register,
          content,
          fn _match, head, _accept, known ->
            accepted = Enum.uniq(String.split(known, ~r/[\s,:]+/, trim: true) ++ fields)
            head <> "      accept [#{Enum.map_join(accepted, ", ", &(":" <> &1))}]\n"
          end,
          global: false
        )
      end)
    end
  end
end
