defmodule Lagrange.ModelAccess.Api.Tools do
  @moduledoc """
  The tools an `:api` loop offers and how each call runs (`model-access/FR-050`).

  The names are the delegated CLI's: the profile's `:tools` and
  `:disallowed_tools` narrow both kinds alike, and a grant's platform tools are
  offered as `mcp__<slug>__<name>` and called through `Lagrange.Engine.Mcp`. Every
  file and shell tool runs through `Lagrange.ModelAccess.Api.Shell`, so the
  sandbox, not this module, decides which paths a call reaches.

  An image a platform tool returns goes to the model as an image block
  (`model-access/FR-062`). The event line keeps the CLI's text-only result.
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.ModelAccess.Api.Shell
  alias Lagrange.ModelAccess.ToolNames

  @builtin %{
    "Bash" => %{
      "description" => "Runs a shell command in the workspace and returns its output.",
      "input_schema" => %{
        "type" => "object",
        "properties" => %{
          "command" => %{"type" => "string"},
          "timeout" => %{"type" => "integer", "description" => "Milliseconds, at most 600000."}
        },
        "required" => ["command"]
      }
    },
    "Read" => %{
      "description" => "Reads a file, numbering its lines.",
      "input_schema" => %{
        "type" => "object",
        "properties" => %{
          "file_path" => %{"type" => "string"},
          "offset" => %{"type" => "integer"},
          "limit" => %{"type" => "integer"}
        },
        "required" => ["file_path"]
      }
    },
    "Write" => %{
      "description" => "Writes a file, creating its directories.",
      "input_schema" => %{
        "type" => "object",
        "properties" => %{
          "file_path" => %{"type" => "string"},
          "content" => %{"type" => "string"}
        },
        "required" => ["file_path", "content"]
      }
    },
    "Edit" => %{
      "description" =>
        "Replaces old_string with new_string in a file; old_string must be unique unless replace_all.",
      "input_schema" => %{
        "type" => "object",
        "properties" => %{
          "file_path" => %{"type" => "string"},
          "old_string" => %{"type" => "string"},
          "new_string" => %{"type" => "string"},
          "replace_all" => %{"type" => "boolean"}
        },
        "required" => ["file_path", "old_string", "new_string"]
      }
    },
    "Glob" => %{
      "description" => "Lists files matching a glob pattern such as **/*.ex.",
      "input_schema" => %{
        "type" => "object",
        "properties" => %{"pattern" => %{"type" => "string"}, "path" => %{"type" => "string"}},
        "required" => ["pattern"]
      }
    },
    "Grep" => %{
      "description" => "Searches files for an extended regular expression.",
      "input_schema" => %{
        "type" => "object",
        "properties" => %{
          "pattern" => %{"type" => "string"},
          "path" => %{"type" => "string"},
          "output_mode" => %{"type" => "string", "enum" => ["content", "files_with_matches"]}
        },
        "required" => ["pattern"]
      }
    },
    "LS" => %{
      "description" => "Lists a directory.",
      "input_schema" => %{
        "type" => "object",
        "properties" => %{"path" => %{"type" => "string"}},
        "required" => ["path"]
      }
    }
  }

  @order ~w(Bash Read Write Edit Glob Grep LS)

  @initialize %{
    "protocolVersion" => "2025-06-18",
    "capabilities" => %{},
    "clientInfo" => %{"name" => "lagrange", "version" => "1"}
  }

  @doc """
  The tool definitions a launch offers, for the Messages API's `tools`.

  `opts[:tools]` is `"default"`, a list or absent, as the CLI's `--tools`;
  names the loop cannot run are left out and logged. A grant `token` adds the
  grant's platform tools.
  """
  @spec definitions(keyword(), String.t() | nil) :: [map()]
  def definitions(opts, token) do
    builtin(opts) ++
      mcp(token, Keyword.get(opts, :disallowed_tools, [])) ++
      Enum.flat_map(Keyword.get(opts, :mcp_servers, []), &declared/1)
  end

  # `model-access/FR-073`: a declared server's tools, under the names the
  # delegated CLI gives them, unfiltered by the profile.
  defp declared({server, route}) do
    _ = mcp_request(route, "initialize", @initialize)

    _ =
      Lagrange.Engine.Mcp.handle(
        "POST",
        route,
        ~s({"jsonrpc":"2.0","method":"notifications/initialized"})
      )

    case mcp_request(route, "tools/list", %{}) do
      {:ok, %{"tools" => tools}} ->
        for tool <- tools do
          %{
            "name" => "mcp__#{server}__" <> tool["name"],
            "description" => tool["description"] || "",
            "input_schema" => tool["inputSchema"] || %{"type" => "object"}
          }
        end

      _unavailable ->
        []
    end
  end

  @doc "The names `definitions/2` offers."
  @spec names([map()]) :: [String.t()]
  def names(definitions), do: Enum.map(definitions, & &1["name"])

  defp builtin(opts) do
    wanted =
      case Keyword.get(opts, :tools, "default") do
        "default" -> @order
        nil -> @order
        names when is_list(names) -> Enum.map(names, &to_string/1)
      end

    disallowed = Enum.map(Keyword.get(opts, :disallowed_tools, []), &to_string/1)

    case Enum.reject(wanted, &(&1 in @order)) do
      [] -> :ok
      missing -> Logger.info("the :api loop does not offer #{Enum.join(missing, ", ")}")
    end

    for name <- @order, name in wanted, name not in disallowed do
      Map.put(@builtin[name], "name", name)
    end
  end

  defp mcp(nil, _disallowed), do: []

  defp mcp(token, disallowed) do
    case mcp_request(token, "tools/list", %{}) do
      {:ok, %{"tools" => tools}} ->
        refused = Enum.map(disallowed, &ToolNames.current/1)

        for tool <- tools,
            name = ToolNames.prefix() <> tool["name"],
            name not in refused do
          %{
            "name" => name,
            "description" => tool["description"] || "",
            "input_schema" => tool["inputSchema"] || %{"type" => "object"}
          }
        end

      _unavailable ->
        []
    end
  end

  @doc """
  Runs one tool call. Answers `{content, error?}`, the content a string, or
  blocks when it holds an image; a failure is a result the model reads, never a
  raise.
  """
  @spec call(String.t(), map(), Shell.place(), String.t() | nil, [{String.t(), String.t()}]) ::
          {String.t() | [map()], boolean()}
  def call(name, input, place, token, servers \\ []) do
    case {declared_tool(name, servers), platform_tool(name), token} do
      {{route, tool}, _platform, _token} ->
        call_platform(tool, input, route)

      {nil, tool, token} when is_binary(tool) and is_binary(token) ->
        call_platform(tool, input, token)

      _builtin ->
        call_builtin(name, input, place)
    end
  end

  defp declared_tool(name, servers) do
    Enum.find_value(servers, fn {server, route} ->
      prefix = "mcp__#{server}__"
      if String.starts_with?(name, prefix), do: {route, String.replace_prefix(name, prefix, "")}
    end)
  end

  @doc "A tool result as its event line carries it: the text, no image's bytes."
  @spec as_text(map()) :: map()
  def as_text(%{"content" => blocks} = result) when is_list(blocks),
    do: %{result | "content" => joined(blocks)}

  def as_text(result), do: result

  defp call_platform(name, input, token) do
    case mcp_request(token, "tools/call", %{"name" => name, "arguments" => input}) do
      {:ok, %{"content" => content} = result} ->
        {platform_content(content), result["isError"] == true}

      {:error, reason} ->
        {"the platform tool #{name} failed: #{inspect(reason)}", true}
    end
  end

  defp platform_content(content) do
    if Enum.any?(content, &(&1["type"] == "image")),
      do: Enum.flat_map(content, &block/1),
      else: content |> joined() |> Shell.text()
  end

  defp joined(blocks) do
    blocks |> Enum.map(& &1["text"]) |> Enum.reject(&is_nil/1) |> Enum.join("\n")
  end

  defp block(%{"type" => "image", "data" => data, "mimeType" => media_type}) do
    [
      %{
        "type" => "image",
        "source" => %{"type" => "base64", "media_type" => media_type, "data" => data}
      }
    ]
  end

  defp block(%{"type" => "text", "text" => text}) when text != "",
    do: [%{"type" => "text", "text" => Shell.text(text)}]

  defp block(_other), do: []

  defp call_builtin(name, input, place) do
    case run(name, input, place) do
      {:ok, text} -> {Shell.text(text), false}
      {:error, text} -> {Shell.text(text), true}
    end
  end

  defp platform_tool(name) do
    prefix = ToolNames.prefix()
    current = ToolNames.current(name)

    if String.starts_with?(current, prefix), do: String.replace_prefix(current, prefix, "")
  end

  defp run("Bash", %{"command" => command} = input, place) do
    timeout = min(input["timeout"] || 120_000, 600_000)
    Shell.run(["/bin/bash", "-c", command], place, timeout_ms: timeout)
  end

  defp run("Read", %{"file_path" => path} = input, place) do
    with {:ok, body} <- Shell.whole(["/bin/cat", "--", path], place) do
      offset = max((input["offset"] || 1) - 1, 0)

      lines =
        body
        |> String.split("\n")
        |> Enum.with_index(1)
        |> Enum.drop(offset)
        |> Enum.take(input["limit"] || 2000)

      {:ok, Enum.map_join(lines, "\n", fn {line, n} -> "#{n}\t#{line}" end)}
    end
  end

  defp run("Write", %{"file_path" => path, "content" => content}, place) do
    with {:ok, _} <- write(path, content, place), do: {:ok, "wrote #{path}"}
  end

  defp run(
         "Edit",
         %{"file_path" => path, "old_string" => old, "new_string" => new} = input,
         place
       ) do
    with {:ok, body} <- Shell.whole(["/bin/cat", "--", path], place),
         {:ok, edited} <- replace(body, old, new, input["replace_all"] == true),
         {:ok, _} <- write(path, edited, place) do
      {:ok, "edited #{path}"}
    end
  end

  defp run("Glob", %{"pattern" => pattern} = input, place) do
    root = input["path"] || "."

    with {:ok, listing} <- Shell.whole(["/usr/bin/find", root, "-type", "f"], place) do
      regex = glob_regex(pattern)

      {:ok,
       listing
       |> String.split("\n", trim: true)
       |> Enum.filter(&Regex.match?(regex, relative(&1, root)))
       |> Enum.sort()
       |> Enum.join("\n")}
    end
  end

  defp run("Grep", %{"pattern" => pattern} = input, place) do
    flag = if input["output_mode"] == "files_with_matches", do: "-rlE", else: "-rnE"

    case Shell.run(["/usr/bin/grep", flag, "--", pattern, input["path"] || "."], place) do
      {:error, output} ->
        if output =~ "(exit status 1)", do: {:ok, "no matches"}, else: {:error, output}

      found ->
        found
    end
  end

  defp run("LS", %{"path" => path}, place), do: Shell.run(["/bin/ls", "-la", "--", path], place)

  defp run(name, _input, _place),
    do: {:error, "there is no tool named #{name} or its input is incomplete"}

  defp write(path, content, place) do
    Shell.run(
      ["/bin/sh", "-c", ~S{mkdir -p "$(dirname "$1")" && cat > "$1"}, "sh", path],
      place,
      stdin: content
    )
  end

  defp replace(body, old, new, true), do: {:ok, String.replace(body, old, new)}

  defp replace(body, old, new, false) do
    case length(String.split(body, old)) - 1 do
      1 -> {:ok, String.replace(body, old, new)}
      0 -> {:error, "old_string was not found"}
      n -> {:error, "old_string occurs #{n} times; give more context or set replace_all"}
    end
  end

  defp relative(path, root),
    do: path |> String.replace_prefix(String.trim_trailing(root, "/") <> "/", "")

  defp glob_regex(pattern) do
    body =
      pattern
      |> String.replace_prefix("./", "")
      |> Regex.escape()
      |> String.replace("\\*\\*/", "(?:.*/)?")
      |> String.replace("\\*\\*", ".*")
      |> String.replace("\\*", "[^/]*")
      |> String.replace("\\?", "[^/]")

    Regex.compile!("^" <> body <> "$")
  end

  defp mcp_request(token, method, params) do
    body = Jason.encode!(%{"jsonrpc" => "2.0", "id" => 1, "method" => method, "params" => params})

    case Lagrange.Engine.Mcp.handle("POST", token, body) do
      {200, response} ->
        case Jason.decode(response) do
          {:ok, %{"result" => result}} -> {:ok, result}
          {:ok, %{"error" => error}} -> {:error, error}
          other -> {:error, other}
        end

      {status, _body} ->
        {:error, {:status, status}}
    end
  end
end
