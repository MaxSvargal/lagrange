defmodule Gatehouse.OpenSpec.SetupHarnesses do
  @moduledoc """
  The harness step of a product's setup (`coding-loop/FR-759`): installs the
  orchestrator into each harness on `PATH`, or into those
  `LAGRANGE_SETUP_HARNESSES` names (`none` for no harness), and writes no
  tracked file. Claude Code gets the `gatehouse` marketplace and the
  `gatehouse-openspec` plugin at local scope; Codex gets the operator role's
  skills and MCP entry.
  """
  @moduledoc tier: :internal

  @harnesses ~w(claude codex)
  @plugin "gatehouse-openspec@gatehouse"
  @local_settings ".claude/settings.local.json"

  @type result :: {harness :: String.t(), :ok | :done | :skipped | :failed, detail :: String.t()}

  @doc """
  Options: `env:` (a map, else the process environment), `find:` (finds an
  executable), `cmd:` (runs `{exe, args}`, returns `{output, status}`) and
  `marketplace:` (the directory holding `.claude-plugin/marketplace.json`)
  and `root:` (the product's checkout, the current directory by default).
  """
  @spec run(keyword()) :: [result()]
  def run(opts \\ []) do
    env = Keyword.get_lazy(opts, :env, &System.get_env/0)
    find = Keyword.get(opts, :find, &System.find_executable/1)
    cmd = Keyword.get(opts, :cmd, &cmd/2)
    marketplace = Keyword.get_lazy(opts, :marketplace, &marketplace/0)
    root = Keyword.get_lazy(opts, :root, &File.cwd!/0)

    case env["LAGRANGE_SETUP_HARNESSES"] do
      "none" ->
        [{"harnesses", :skipped, "LAGRANGE_SETUP_HARNESSES=none"}]

      named ->
        wanted = if named in [nil, ""], do: @harnesses, else: String.split(named, ",", trim: true)

        for harness <- wanted do
          cond do
            harness not in @harnesses ->
              {harness, :failed, "not a harness setup knows; name claude, codex or none"}

            find.(harness) == nil ->
              {harness, :skipped, "#{harness} is not on PATH"}

            true ->
              install(harness, cmd, marketplace, root)
          end
        end
    end
  end

  defp install("claude", cmd, marketplace, root) do
    exclude_local_settings(root)

    with {:ok, plugins} <- call(cmd, "claude", ~w(plugin list)),
         false <- String.contains?(plugins, @plugin),
         {:ok, markets} <- call(cmd, "claude", ~w(plugin marketplace list)),
         :ok <- add_marketplace(markets, cmd, marketplace),
         {:ok, _} <- call(cmd, "claude", ["plugin", "install", @plugin, "--scope", "local"]) do
      {"claude", :done, "installed #{@plugin} at local scope"}
    else
      true -> {"claude", :ok, "#{@plugin} is installed"}
      {:error, detail} -> {"claude", :failed, detail}
    end
  end

  defp install("codex", cmd, _marketplace, _root) do
    case call(cmd, "mix", ~w(gatehouse.openspec.skills --role operator --agents codex)) do
      {:ok, _} -> {"codex", :ok, "operator skills and the lagrange-loop MCP entry"}
      {:error, detail} -> {"codex", :failed, detail}
    end
  end

  defp add_marketplace(markets, cmd, marketplace) do
    if markets =~ ~r/\bgatehouse\b/ do
      :ok
    else
      with {:ok, _} <-
             call(cmd, "claude", ["plugin", "marketplace", "add", marketplace, "--scope", "local"]),
           do: :ok
    end
  end

  defp exclude_local_settings(root) do
    line = "/" <> @local_settings

    with %{exclude: exclude} <- Gatehouse.OpenSpec.SkillsInstall.Checkout.open(root) do
      text = if File.exists?(exclude), do: File.read!(exclude), else: ""

      unless line in String.split(text, "\n") do
        text = if text == "" or String.ends_with?(text, "\n"), do: text, else: text <> "\n"
        File.mkdir_p!(Path.dirname(exclude))
        File.write!(exclude, text <> line <> "\n")
      end
    end

    :ok
  end

  defp call(cmd, exe, args) do
    case cmd.(exe, args) do
      {out, 0} ->
        {:ok, out}

      {out, status} ->
        {:error, "`#{Enum.join([exe | args], " ")}` exited #{status}: #{String.trim(out)}"}
    end
  end

  defp cmd(exe, args) do
    case System.find_executable(exe) do
      nil -> {"#{exe} is not on PATH", 127}
      path -> System.cmd(path, args, stderr_to_stdout: true)
    end
  end

  defp marketplace do
    package = Mix.Project.deps_paths()[:gatehouse_openspec] || Path.expand("../../..", __DIR__)
    root = Path.expand("../..", package)
    relative = Path.relative_to_cwd(root)
    if relative == root, do: root, else: "./" <> relative
  end
end
