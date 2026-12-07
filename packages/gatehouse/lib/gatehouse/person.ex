defmodule Gatehouse.Person do
  @moduledoc """
  The person a checkout's git configuration names, as a `Person:` trailer
  writes it: `Name <email>`. Approving a change and raising a ceiling
  (`verification/FR-1277`) name the person the same way.
  """
  @moduledoc tier: :internal

  @doc "`user.name <user.email>` of the git configuration at `root`, leaving out an unset part."
  @spec git(Path.t()) :: String.t()
  def git(root) do
    name = config(root, "user.name")
    email = config(root, "user.email")
    Enum.join(Enum.reject([name, email && "<#{email}>"], &is_nil/1), " ")
  end

  @doc "The lowercased email of a `Name <email>` or bare `email` text, else `nil`."
  @spec email(String.t()) :: String.t() | nil
  def email(text) do
    case Regex.run(~r/<([^<>\s]+@[^<>\s]+)>\s*$/, text) do
      [_whole, email] ->
        String.downcase(email)

      nil ->
        text = String.trim(text)
        if text =~ ~r/^[^<>\s]+@[^<>\s]+$/, do: String.downcase(text)
    end
  end

  @doc """
  Whether a `Person:` trailer's `person` is the commit's `author` email and
  `persons` (lowercased emails, `persons:` at the base) lists it
  (`verification/FR-9138`).
  """
  @spec listed_author?(String.t() | nil, String.t(), [String.t()]) :: boolean()
  def listed_author?(person, author, persons) do
    email = email(person || "")
    email != nil and email == String.downcase(author) and email in persons
  end

  defp config(root, key) do
    case System.cmd("git", ["config", key], cd: root, stderr_to_stdout: true) do
      {value, 0} -> String.trim(value)
      _ -> nil
    end
  end
end
