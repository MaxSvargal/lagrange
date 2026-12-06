defmodule Lagrange.Hosting.Mail.Sender do
  @moduledoc """
  Who a project's mail comes from (`sandbox/FR-1567`): the product's
  `mail_sender/1` answer, else the project's name at the platform's
  application mail domain. `rewrite/2` puts that sender on a message, so the
  relay only ever sees the platform's domain.
  """
  @moduledoc tier: :public

  alias Lagrange.Hosting.Mail
  alias Lagrange.Hosting.Product

  @type t :: %{name: String.t(), address: String.t(), reply_to: String.t() | nil}

  @doc "The sender of `project`."
  @spec resolve(struct()) :: t()
  def resolve(project) do
    case product_sender(project) do
      %{address: address} = sender when is_binary(address) ->
        %{
          name: sender[:name] || project.name,
          address: address,
          reply_to: sender[:reply_to]
        }

      _none ->
        %{name: project.name, address: default_address(project), reply_to: nil}
    end
  end

  defp product_sender(project) do
    product = Mail.setting(:product) || Product.impl()

    if is_atom(product) and product != nil and Code.ensure_loaded?(product) and
         function_exported?(product, :mail_sender, 1),
       do: product.mail_sender(project)
  end

  defp default_address(project) do
    slug =
      case Slug.slugify(to_string(project.name)) do
        slug when is_binary(slug) and slug != "" -> slug
        _unnamed -> project.id
      end

    "#{slug}@#{domain()}"
  end

  defp domain do
    Mail.setting(:application_domain) ||
      Lagrange.Config.get_env(:lagrange_hosting, Lagrange.Hosting.Routing, [])[:base_domain] ||
      "localhost"
  end

  @doc false
  @spec header(t()) :: String.t()
  def header(%{name: name, address: address}), do: "#{display(name)} <#{address}>"

  defp display(name) do
    name = to_string(name)

    if String.match?(name, ~r/\A[\x20-\x7e]*\z/),
      do: ~s("#{String.replace(name, ~r/(["\\])/, "\\\\\\1")}"),
      else: "=?UTF-8?B?#{Base.encode64(name)}?="
  end

  @doc """
  `raw` with its `From` set to `sender` and its `Reply-To` to the sender's
  reply-to. An application's own `From` is kept only when it names the
  sender's address with a display name of its own; the body is untouched.
  """
  @spec rewrite(binary(), t()) :: binary()
  def rewrite(raw, sender) do
    {head, rest} = split(raw)
    lines = unfold(head)
    own = Enum.find(lines, &header?(&1, "from"))

    from =
      if own && String.contains?(own, "<") &&
           address_of(own) == String.downcase(sender.address),
         do: own,
         else: "From: " <> header(sender)

    kept = Enum.reject(lines, &(header?(&1, "from") or header?(&1, "reply-to")))
    reply = if sender.reply_to, do: ["Reply-To: " <> sender.reply_to], else: []

    Enum.join(kept ++ [from] ++ reply, "\r\n") <> rest
  end

  defp split(raw) do
    case :binary.split(raw, "\r\n\r\n") do
      [head, body] -> {head, "\r\n\r\n" <> body}
      [head] -> {head, "\r\n\r\n"}
    end
  end

  defp unfold(head) do
    head
    |> String.split("\r\n")
    |> Enum.reduce([], fn
      <<c, _::binary>> = line, [last | rest] when c in [?\s, ?\t] ->
        [last <> "\r\n" <> line | rest]

      line, acc ->
        [line | acc]
    end)
    |> Enum.reverse()
  end

  defp header?(line, name) do
    case String.split(line, ":", parts: 2) do
      [field, _value] -> String.downcase(String.trim(field)) == name
      _other -> false
    end
  end

  defp address_of(header) do
    case Regex.run(~r/<([^>]+)>/, header) || Regex.run(~r/:\s*([^\s<>]+@[^\s<>]+)/, header) do
      [_all, address] -> String.downcase(String.trim(address))
      nil -> nil
    end
  end
end
