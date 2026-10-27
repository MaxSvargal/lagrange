defmodule LagrangeGen.Uploads do
  @moduledoc """
  `<App>Web.Uploads` for a web app: each file input its operations send,
  allowed as a LiveView upload within its size limit, and taken from the
  socket as the file a submission carries (`design/FR-375`).
  """

  alias LagrangeGen.Traits

  @doc "The module of `web`, allowing a file input per attached file of `plan`."
  def source(web, plan) do
    uploads =
      plan.entities
      |> Enum.flat_map(fn entity ->
        case Traits.files(entity) do
          %{fields: fields, max_bytes: max} ->
            for field <- fields, do: {field, max}

          nil ->
            []
        end
      end)
      |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
      |> Enum.map(fn {field, limits} -> {field, inspect(Enum.max(limits))} end)
      |> LagrangeGen.atom_keys_source(:map)

    """
    defmodule #{inspect(web)}.Uploads do
      @moduledoc "The files a page's forms send, as LiveView uploads: allowed on mount, taken on submit."

      @uploads #{uploads}

      def allow(socket) do
        Enum.reduce(@uploads, socket, fn {name, max}, socket ->
          Phoenix.LiveView.allow_upload(socket, name, accept: :any, max_entries: 1, max_file_size: max)
        end)
      end

      def taken(socket) do
        Enum.reduce(@uploads, {%{}, socket}, fn {name, _max}, {files, socket} ->
          case socket.assigns[:uploads][name] do
            nil -> {files, socket}
            config -> take(files, socket, name, config)
          end
        end)
      end

      defp take(files, socket, name, config) do
        case Enum.find(config.entries, &(not &1.valid?)) do
          nil ->
            case Phoenix.LiveView.consume_uploaded_entries(socket, name, &kept/2) do
              [upload | _more] -> {Map.put(files, Atom.to_string(name), upload), socket}
              [] -> {files, socket}
            end

          refused ->
            reason = Enum.find_value(config.errors, :not_accepted, fn {ref, error} -> ref == refused.ref && error end)
            held = %LagrangeApp.Traits.Attach.Refused{reason: reason, filename: refused.client_name}
            {Map.put(files, Atom.to_string(name), held), Phoenix.LiveView.cancel_upload(socket, name, refused.ref)}
        end
      end

      defp kept(%{path: path}, entry) do
        copy = Plug.Upload.random_file!("upload")
        File.cp!(path, copy)
        {:ok, %Plug.Upload{path: copy, filename: entry.client_name, content_type: entry.client_type}}
      end
    end
    """
    |> Code.format_string!()
    |> IO.iodata_to_binary()
    |> Kernel.<>("\n")
  end
end
