defmodule LagrangeWeb.Shell.Draft do
  @moduledoc """
  The keys the `.Draft` hook keeps unsent text under in the browser;
  `LagrangeWeb.Shell.Live.Drafts.clear/2` forgets one.
  """
  @moduledoc tier: :public
  use Phoenix.Component

  @hook "LagrangeWeb.Shell.Draft.Draft"

  @doc "The composer's key: the open conversation's, a project's next one, or the landing's."
  @spec composer(map()) :: String.t()
  def composer(assigns), do: composer(assigns[:selected_conversation_id], assigns[:project])

  @spec composer(String.t() | nil, map() | nil) :: String.t()
  def composer(id, _project) when is_binary(id), do: conversation(id)
  def composer(_id, %{project: %{id: id}}), do: "draft:composer:project:#{id}:new"
  def composer(_id, _project), do: "draft:composer:landing"

  @doc "The composer's key inside one conversation."
  @spec conversation(String.t()) :: String.t()
  def conversation(id), do: "draft:composer:conv:" <> id

  @spec code(String.t() | nil, String.t()) :: String.t()
  def code(nil, variant_id), do: "draft:code:" <> variant_id
  def code(project_id, path), do: "draft:code:#{project_id}:#{path}"

  @doc "A form field's key: `draft:form:<form>:<id>`."
  @spec form(String.t(), term()) :: String.t()
  def form(form, id), do: "draft:form:#{form}:#{id}"

  @doc "The attributes that put a field under the `.Draft` hook, over its stored `base`."
  @spec field(String.t(), String.t() | nil) :: map()
  def field(key, base \\ ""),
    do: %{"phx-hook" => @hook, "data-draft-key" => key, "data-draft-base" => base || ""}

  @doc "`field/2` for a record's attribute in a `form/2` keyed by the record's id."
  @spec over(String.t(), Phoenix.HTML.Form.t(), atom()) :: map()
  def over(form, %Phoenix.HTML.Form{data: data}, attribute),
    do: field(form(form, data.id), Map.get(data, attribute))

  @doc false
  def hook(assigns) do
    ~H"""
    <script :type={Phoenix.LiveView.ColocatedHook} name=".Draft">
      import hook from "@/js/studio/draft/draft_hook.js";
      export default hook;
    </script>
    """
  end
end
