defmodule LagrangeHost.Source do
  @moduledoc """
  The Lagrange revision a host repository converges from (`deployment/FR-474`): the commit
  of the checkout that holds the loaded `lagrange_host`, its ref, and the repository's pin,
  the `lagrange` entry of its `mix.lock`.
  """
  @moduledoc tier: :internal

  alias LagrangeHost.Report

  @deployed "packages/lagrange_host/priv/ansible"

  @type t :: %{
          checkout: Path.t(),
          commit: String.t() | nil,
          ref: String.t() | nil,
          dirty: boolean(),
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

    dirty = commit != nil and git(checkout, ~w(status --porcelain)) not in [nil, ""]

    %{checkout: checkout, commit: commit, ref: ref, dirty: dirty, pin: pin(root)}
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

  @doc """
  The `ansible-playbook` arguments that hand `source` to the play, none without a commit:
  its commit, ref and whether the checkout held uncommitted changes (`deployment/FR-442`).
  """
  @spec extra_vars(t()) :: [String.t()]
  def extra_vars(%{commit: nil}), do: []

  def extra_vars(%{commit: commit, ref: ref} = source),
    do: [
      "-e",
      JSON.encode!(%{
        lagrange_source: %{commit: commit, ref: ref, dirty: Map.get(source, :dirty, false)}
      })
    ]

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

  @doc """
  The `PIN-LAG` row of the repository at `root` (`deployment/FR-1601`): the pin against the
  `main` of the pin's remote, read with `git ls-remote`, with the commits behind and those
  touching `packages/lagrange_host/priv/ansible` counted in a scratch repository under `_build/lagrange/`, never in
  `deps/`. `nil` without a git pin. It never fails.
  """
  @spec lag(Path.t()) :: Report.item() | nil
  def lag(root) do
    case lock_entry(root) do
      {:git, url, pin, _opts} ->
        case main(url) do
          {:ok, ^pin} -> Report.item("ok", "PIN-LAG", "pin #{pin} is main of #{url}")
          {:ok, main} -> behind(root, url, pin, main)
          {:error, message} -> Report.item("warn", "PIN-LAG", "pin #{pin}: #{message}")
        end

      _ ->
        nil
    end
  end

  @doc "The sha of `refs/heads/main` at `url`, read with `git ls-remote`."
  @spec main(String.t()) :: {:ok, String.t()} | {:error, String.t()}
  def main(url) do
    case run_git(["ls-remote", url, "refs/heads/main"]) do
      {out, 0} ->
        case String.split(out) do
          [sha, "refs/heads/main" | _] -> {:ok, sha}
          _ -> {:error, "the main of #{url} is unknown: git ls-remote names no refs/heads/main"}
        end

      {out, status} ->
        {:error,
         "the main of #{url} is unknown: git ls-remote exited #{status}: #{last_line(out)}"}
    end
  end

  @doc "The `git:` URL and commit of the `lagrange` entry of `root`'s `mix.lock`, or `nil`."
  @spec lock_pin(Path.t()) :: {String.t(), String.t()} | nil
  def lock_pin(root) do
    case lock_entry(root) do
      {:git, url, commit, _opts} -> {url, commit}
      _ -> nil
    end
  end

  @doc """
  The pin preflight of the repository at `root`: whether the source of its `lagrange` pin
  holds the pinned commit, read before any host step. A local path is asked with
  `git cat-file`; a URL with `git ls-remote`, and, when no ref names the commit, a shallow
  fetch of it into a scratch repository under `_build/lagrange/`. `nil` without a git pin;
  a `fail` row only when the source answers and lacks the commit, a `warn` row when it
  does not answer. `git` runs a git command as `System.cmd/3` does.
  """
  @spec preflight(Path.t(), (String.t(), [String.t()], keyword() -> {term(), integer()})) ::
          Report.item() | nil
  def preflight(root, git \\ &System.cmd/3) do
    case lock_pin(root) do
      {url, pin} -> held(root, url, pin, git)
      nil -> nil
    end
  end

  defp held(root, url, pin, git) do
    local = Path.expand(url, root)

    if not String.contains?(url, "://") and File.dir?(local) do
      local_held(local, url, pin, git)
    else
      remote_held(root, url, pin, git)
    end
  end

  defp local_held(dir, url, pin, git) do
    case git_cmd(git, ["-C", dir, "cat-file", "-e", pin <> "^{commit}"]) do
      {_, 0} -> source_ok(url, pin)
      {_, _status} -> source_lacks(url, pin)
    end
  end

  defp remote_held(root, url, pin, git) do
    case git_cmd(git, ["ls-remote", url]) do
      {out, 0} ->
        if pin in listed_shas(out) or fetched?(root, url, pin, git),
          do: source_ok(url, pin),
          else: source_lacks(url, pin)

      {out, status} ->
        Report.item(
          "warn",
          "pin-source",
          "#{url} did not answer whether it holds the pin #{pin}: git ls-remote exited " <>
            "#{status}: #{last_line(to_text(out))}"
        )
    end
  end

  defp listed_shas(out) do
    for line <- String.split(to_text(out), "\n", trim: true),
        [sha | _] <- [String.split(line)],
        do: sha
  end

  defp fetched?(root, url, pin, git) do
    scratch = Path.join(root, "_build/lagrange/preflight.git")

    with {_, 0} <- scratch_git(scratch, git),
         {_, 0} <-
           git_cmd(git, ["--git-dir=" <> scratch, "fetch", "--quiet", "--depth=1", url, pin]) do
      true
    else
      _ -> false
    end
  end

  defp scratch_git(scratch, git) do
    if File.dir?(Path.join(scratch, "objects")) do
      {"", 0}
    else
      File.mkdir_p!(scratch)
      git_cmd(git, ["init", "--quiet", "--bare", scratch])
    end
  end

  defp source_ok(url, pin), do: Report.item("ok", "pin-source", "#{url} holds the pin #{pin}")

  defp source_lacks(url, pin),
    do:
      Report.item(
        "fail",
        "pin-source",
        "#{url} does not hold the pin #{pin}; no host step ran",
        "push #{pin} to #{url}, or pin a commit it holds"
      )

  defp git_cmd(git, args) do
    git.("git", args, stderr_to_stdout: true, env: [{"GIT_TERMINAL_PROMPT", "0"}])
  rescue
    error in ErlangError -> {Exception.message(error), 1}
  end

  defp to_text(out) when is_binary(out), do: out
  defp to_text(_out), do: ""

  defp behind(root, url, pin, main) do
    scratch = Path.join(root, "_build/lagrange/main.git")
    range = "#{pin}..#{main}"

    counts =
      with {_, 0} <- scratch_repo(scratch),
           {_, 0} <-
             run_git([
               "--git-dir=" <> scratch,
               "fetch",
               "--quiet",
               "--no-tags",
               url,
               "+refs/heads/main:refs/heads/main"
             ]),
           {n, 0} <- run_git(["--git-dir=" <> scratch, "rev-list", "--count", range]),
           {k, 0} <-
             run_git(["--git-dir=" <> scratch, "rev-list", "--count", range, "--", @deployed]) do
        "#{String.trim(n)} commits behind, #{String.trim(k)} touch #{@deployed} (roles and gate scripts)"
      else
        {out, _status} -> "the commits behind are unknown: #{last_line(out)}"
      end

    Report.item(
      "warn",
      "PIN-LAG",
      "pin #{pin}, main #{main} of #{url}: #{counts}; mix host.converge --follow-main converges from main"
    )
  end

  defp scratch_repo(scratch) do
    if File.dir?(Path.join(scratch, "objects")) do
      {"", 0}
    else
      File.mkdir_p!(scratch)
      run_git(["init", "--quiet", "--bare", scratch])
    end
  end

  defp run_git(args) do
    System.cmd("git", args, stderr_to_stdout: true, env: [{"GIT_TERMINAL_PROMPT", "0"}])
  rescue
    error in ErlangError -> {Exception.message(error), 1}
  end

  defp last_line(out), do: out |> String.split("\n", trim: true) |> List.last("no output")

  defp lock_entry(root), do: Mix.Dep.Lock.read(Path.join(root, "mix.lock"))[:lagrange]

  defp pin(root) do
    case lock_pin(root) do
      {_url, commit} -> commit
      nil -> nil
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
