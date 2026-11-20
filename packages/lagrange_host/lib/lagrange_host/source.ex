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

  @doc """
  A clone of `checkout` at the commit `ref` names, under `parent`, made once per commit
  (`deployment/FR-475`). A ref the checkout lacks is fetched from its `origin`.
  """
  @spec clone(Path.t(), String.t(), Path.t()) :: {:ok, Path.t()} | {:error, String.t()}
  def clone(checkout, ref, parent) do
    with {:ok, commit} <- resolve(checkout, ref) do
      dir = Path.join(parent, commit)

      if git(dir, ~w(rev-parse HEAD)) == commit,
        do: {:ok, dir},
        else: fresh_clone(checkout, commit, dir)
    end
  end

  defp resolve(checkout, ref) do
    found =
      git(checkout, ["rev-parse", "--verify", "--quiet", ref <> "^{commit}"]) ||
        (git(checkout, ["fetch", "--quiet", "origin", ref]) &&
           git(checkout, ~w(rev-parse --verify --quiet FETCH_HEAD^{commit})))

    if found,
      do: {:ok, found},
      else: {:error, "#{ref} names no commit in #{checkout} or its origin"}
  end

  defp fresh_clone(checkout, commit, dir) do
    File.rm_rf!(dir)
    File.mkdir_p!(Path.dirname(dir))

    with {_, 0} <-
           System.cmd("git", ~w(clone --quiet --shared --no-checkout) ++ [checkout, dir],
             stderr_to_stdout: true
           ),
         {_, 0} <-
           System.cmd("git", ["-C", dir, "checkout", "--quiet", "--detach", commit],
             stderr_to_stdout: true
           ) do
      {:ok, dir}
    else
      {out, _status} -> {:error, "cloning #{checkout} at #{commit}: #{String.trim(out)}"}
    end
  end

  defp pin(root) do
    path = Path.join(root, "mix.lock")
    opts = [file: path, emit_warnings: false]

    with {:ok, text} <- File.read(path),
         {:ok, quoted} <- Code.string_to_quoted(text, opts),
         {%{} = lock, _binding} <- Code.eval_quoted(quoted, [], opts),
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
