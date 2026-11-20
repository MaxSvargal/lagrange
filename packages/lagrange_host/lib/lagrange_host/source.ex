defmodule LagrangeHost.Source do
  @moduledoc """
  The Lagrange revision a host repository converges from (`deployment/FR-474`): the commit
  of the checkout that holds the loaded `lagrange_host`, its ref, and the repository's pin,
  the `lagrange` entry of its `mix.lock`.
  """
  @moduledoc tier: :internal

  alias LagrangeHost.Report

  @type t :: %{
          checkout: Path.t(),
          commit: String.t() | nil,
          ref: String.t() | nil,
          pin: String.t() | nil
        }

  @doc "The Lagrange checkout that holds the loaded `lagrange_host`."
  @spec checkout() :: Path.t()
  def checkout do
    priv = Path.expand(LagrangeHost.priv())
    git(priv, ~w(rev-parse --show-toplevel)) || priv
  end

  @doc """
  The source of a converge in the repository at `root`. `vars` is the environment:
  `LAGRANGE_SOURCE_REF` names the ref `mix host.converge --lagrange` chose.
  """
  @spec read(Path.t(), Path.t(), %{String.t() => String.t()}) :: t()
  def read(root, checkout, vars) do
    commit = git(checkout, ~w(rev-parse HEAD))

    ref =
      case {vars["LAGRANGE_SOURCE_REF"], git(checkout, ~w(rev-parse --abbrev-ref HEAD))} do
        {ref, _} when is_binary(ref) -> ref
        {nil, "HEAD"} -> commit
        {nil, branch} -> branch
      end

    %{checkout: checkout, commit: commit, ref: ref, pin: pin(root)}
  end

  @doc "The one `lagrange` row a converge prints for `source`."
  @spec item(t()) :: Report.item()
  def item(%{commit: nil, checkout: checkout}),
    do:
      Report.item(
        "warn",
        "lagrange",
        "#{checkout} is not a git checkout; the host records no Lagrange revision"
      )

  def item(%{commit: commit, pin: commit, ref: ref}),
    do: Report.item("ok", "lagrange", "#{commit} (#{ref}), the pin")

  def item(%{commit: commit, pin: nil, ref: ref, checkout: checkout}),
    do:
      Report.item(
        "warn",
        "lagrange",
        "#{commit} (#{ref}) from #{checkout}; mix.lock pins no Lagrange revision, so the next " <>
          "converge takes whatever that checkout holds: pin it with lagrange_source(git: URL, ref: COMMIT)"
      )

  def item(%{commit: commit, pin: pin, ref: ref, checkout: checkout}),
    do:
      Report.item(
        "warn",
        "lagrange",
        "#{commit} (#{ref}) from #{checkout}, not the pin #{pin} of mix.lock"
      )

  @doc "The `ansible-playbook` arguments that hand `source` to the play, none without a commit."
  @spec extra_vars(t()) :: [String.t()]
  def extra_vars(%{commit: nil}), do: []

  def extra_vars(%{commit: commit, ref: ref}),
    do: ["-e", JSON.encode!(%{lagrange_source: %{commit: commit, ref: ref}})]

  defp pin(root) do
    path = Path.join(root, "mix.lock")

    with {:ok, text} <- File.read(path),
         {:ok, quoted} <- Code.string_to_quoted(text, warn_on_unnecessary_quotes: false),
         {%{} = lock, _binding} <- Code.eval_quoted(quoted),
         {:git, _url, commit, _opts} <- lock[:lagrange] || lock["lagrange"] do
      commit
    else
      _ -> nil
    end
  end

  defp git(dir, args) do
    case System.cmd("git", ["-C", dir | args], stderr_to_stdout: true) do
      {out, 0} -> String.trim(out)
      _ -> nil
    end
  rescue
    _ in ErlangError -> nil
  end
end
