defmodule LagrangeHost.Rehearse do
  @moduledoc """
  Runs a product's host data end to end without a host (`deployment/FR-083`).

  A fixture is a product tree: `ops/host.exs`, an inventory, a playbook and a Mix
  project. The rehearsal commits it, syntax-checks its playbook against the
  package's roles, builds its release with `release.sh build` and seals it with
  `release.sh activate --no-start`, then reports the release `current` names.
  """

  @fixtures Path.expand("../../test/fixtures", __DIR__)
  @priv Path.expand("../../priv", __DIR__)
  @mix_env ~w(MIX_ENV MIX_DEPS_PATH MIX_BUILD_PATH MIX_LOCKFILE MIX_TARGET MIX_EXS)

  @type report :: %{sha: String.t(), release: String.t(), current: String.t()}

  @doc "The directory a fixture `name` names, or `name` itself when it is a directory."
  @spec fixture(String.t()) :: Path.t()
  def fixture(name), do: if(File.dir?(name), do: name, else: Path.join(@fixtures, name))

  @doc "Rehearses the fixture tree `source` under `work`, a fresh directory."
  @spec run(Path.t(), Path.t()) :: {:ok, report()} | {:error, String.t(), String.t()}
  def run(source, work) do
    checkout = Path.join(work, "checkout")
    root = Path.join(work, "root")
    File.mkdir_p!(Path.join(root, "releases"))
    File.mkdir_p!(Path.join(root, "deployed"))
    File.cp_r!(source, checkout)
    File.mkdir_p!(Path.join(checkout, "packages/lagrange_host"))
    copy_priv(@priv, Path.join(checkout, "packages/lagrange_host/priv"))
    stub = Path.join(work, "systemctl")
    File.write!(stub, "#!/bin/sh\nexit 1\n")
    File.chmod!(stub, 0o755)

    config = LagrangeHost.load(checkout)
    script = Path.join(checkout, "packages/lagrange_host/priv/bin/release.sh")

    env =
      [
        {"LAGRANGE_ROOT", root},
        {"LAGRANGE_PRODUCT_ENV", Path.join(checkout, "ops/host/product.env")},
        {"LAGRANGE_SYSTEMCTL", stub}
      ] ++ Enum.map(@mix_env, &{&1, nil})

    with {:ok, _} <- snapshot(checkout),
         {:ok, sha} <- step("sha", "git", ["rev-parse", "HEAD"], cd: checkout),
         {:ok, _} <- converge(config, checkout),
         {:ok, built} <- step("build", "bash", [script, "build", sha], cd: checkout, env: env),
         digest = built |> String.split("\n", trim: true) |> List.last(),
         {:ok, _} <-
           step("activate", "bash", [script, "activate", "--no-start", sha, digest],
             cd: checkout,
             env: env
           ) do
      current = root |> Path.join("deployed/current") |> File.read_link!()
      release = Path.join([root, "deployed", current, "bin", config.release])

      if File.exists?(release),
        do: {:ok, %{sha: sha, release: config.release, current: current}},
        else: {:error, "report", "#{release} is not in the deployed release"}
    end
  end

  defp converge(config, checkout) do
    {exe, args, opts} = LagrangeHost.converge(config, checkout, args: ["--syntax-check"])
    step("converge", exe, args, opts)
  end

  defp snapshot(checkout) do
    identity = ["-c", "user.name=rehearsal", "-c", "user.email=rehearsal@invalid"]

    with {:ok, _} <- step("git init", "git", ["init", "-q"], cd: checkout),
         {:ok, _} <- step("git add", "git", ["add", "-A"], cd: checkout) do
      step("git snapshot", "git", identity ++ ["commit", "-q", "-m", "fixture"], cd: checkout)
    end
  end

  defp step(name, exe, args, opts) do
    exe_path = System.find_executable(exe) || exe

    case System.cmd(exe_path, args, [stderr_to_stdout: true] ++ opts) do
      {out, 0} -> {:ok, String.trim(out)}
      {out, _} -> {:error, name, out}
    end
  end

  defp copy_priv(source, target) do
    File.mkdir_p!(target)

    for entry <- File.ls!(source), not String.starts_with?(entry, ".collections") do
      from = Path.join(source, entry)
      to = Path.join(target, entry)

      if File.dir?(from) and entry == "ansible",
        do: copy_priv(from, to),
        else: File.cp_r!(from, to)
    end
  end
end
