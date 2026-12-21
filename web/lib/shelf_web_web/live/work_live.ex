defmodule ShelfWebWeb.WorkLive do
  @moduledoc """
  The page of a book: its details, the reading status, the rating, tags, editing, and tabs for the description, the
  contents and the files. Every change goes through shelf (`works.patch`, `works.setTags`, `readingList.*`) and the
  page reads the work again afterwards. The open tab is in the address (`?tab=files`).
  """
  use ShelfWebWeb, :live_view

  import ShelfWebWeb.BookComponents, only: [cover: 1]
  import ShelfWebWeb.UploadComponents, only: [upload_zone: 1]

  alias ShelfWeb.{Drive, Format, Kindle, Rpc}
  alias ShelfWebWeb.Notes

  @fields [
    {"title", "Title", true},
    {"subtitle", "Subtitle", true},
    {"language", "Language", false},
    {"year", "Year", false},
    {"publisher", "Publisher", false},
    {"edition", "Edition", false},
    {"citeKey", "Cite key", false},
    {"series", "Series", false},
    {"seriesIndex", "Series number", false},
    {"isbn", "ISBN", false}
  ]

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> Notes.init()
     |> assign(
       page_title: "Book",
       book: nil,
       missing: false,
       load_error: nil,
       action_error: nil,
       editing: false,
       draft: %{},
       save_error: nil,
       offered: [],
       known_tags: [],
       topic_lists: [],
       tab: nil,
       similar: [],
       links: [],
       web_links: [],
       web_link_error: nil,
       link_found: nil,
       link_chosen: nil,
       link_error: nil,
       merge_found: nil,
       merge_candidate: nil,
       merge_done: nil,
       deleting: false,
       files_done: nil,
       file_deleting: nil,
       moving: nil,
       move_found: nil,
       add: %{},
       convert_file: nil,
       convert_busy: false,
       online: nil,
       online_overwrite: false,
       online_pick: nil,
       online_done: nil,
       kindle: false,
       sending: nil,
       drive: false,
       uploading: nil,
       sent: nil,
       review: "",
       review_draft: "",
       review_done: nil,
       review_error: nil
     )
     |> allow_upload(:file,
       accept: :any,
       max_entries: 1,
       max_file_size: 2 * 1024 ** 3
     )}
  end

  @impl true
  def handle_params(%{"id" => id} = params, _uri, socket) do
    socket =
      if socket.assigns[:id] == id and socket.assigns.book,
        do: socket,
        else: socket |> assign(id: id) |> load()

    {:noreply, assign(socket, tab: params["tab"])}
  end

  # -- loading

  defp load(socket) do
    id = socket.assigns.id

    case Rpc.call("works.get", %{"id" => id}) do
      {:ok, book} ->
        {links, web_links} = links(id)

        assign(socket,
          book: book,
          missing: false,
          load_error: nil,
          page_title: book["title"],
          kindle: Kindle.configured?(),
          drive: Drive.configured?(),
          sent: nil,
          offered: offered_tags(id, book),
          known_tags: known_tags(),
          topic_lists: topic_lists(),
          similar: similar_books(id),
          links: links,
          web_links: web_links,
          note_names: Map.new(book["files"], &{&1["id"], &1["name"]})
        )
        |> load_review()
        |> Notes.load({:work, id})

      {:error, {:not_found, _}} ->
        assign(socket, book: nil, missing: true, load_error: nil)

      {:error, {_, message}} ->
        assign(socket, book: nil, missing: false, load_error: message)
    end
  end

  # The review is the file review.md of the work (F-APP-28). A work that shelf cannot answer for has an empty one.
  defp load_review(socket) do
    text =
      case Rpc.call("reviews.get", %{"id" => socket.assigns.id}) do
        {:ok, %{"content" => content}} when is_binary(content) -> content
        _ -> ""
      end

    assign(socket, review: text, review_draft: text, review_done: nil, review_error: nil)
  end

  defp reload(socket) do
    case Rpc.call("works.get", %{"id" => socket.assigns.id}) do
      {:ok, book} ->
        assign(socket,
          book: book,
          page_title: book["title"],
          offered: offered_tags(socket.assigns.id, book),
          known_tags: known_tags()
        )

      {:error, {_, message}} ->
        assign(socket, action_error: message)
    end
  end

  defp topic_lists do
    case Rpc.call("lists.list", %{}) do
      {:ok, %{"lists" => lists}} -> lists
      _ -> []
    end
  end

  defp on_list?(book, list), do: Enum.any?(book["lists"] || [], &(&1["id"] == list["id"]))

  defp similar_books(id) do
    case Rpc.call("works.similar", %{"id" => id, "limit" => 6}) do
      {:ok, %{"results" => list}} -> list
      _ -> []
    end
  end

  # The linked works and the addresses that belong to the work (F-APP-30).
  defp links(id) do
    case Rpc.call("works.links", %{"id" => id}) do
      {:ok, %{"links" => list} = result} -> {list, result["webLinks"] || []}
      _ -> {[], []}
    end
  end

  defp web_link_call(socket, method, args) do
    case Rpc.call(method, args) do
      {:ok, %{"webLinks" => list}} ->
        {:noreply, assign(socket, web_links: list, web_link_error: nil)}

      {:error, {_, message}} ->
        {:noreply, assign(socket, web_link_error: message)}
    end
  end

  # Other works whose title has the words, for linking and merging (the work itself is left out).
  defp find_works(query, self) do
    case String.trim(query) do
      "" ->
        nil

      text ->
        q = ~s(title:"#{String.replace(text, "\"", "")}")

        case Rpc.call("works.browse", %{"q" => q, "limit" => 6}) do
          {:ok, %{"items" => items}} -> Enum.reject(items, &(&1["id"] == self))
          _ -> []
        end
    end
  end

  defp offered_tags(id, book) do
    case Rpc.call("works.tagSuggestions", %{"id" => id, "limit" => 8}) do
      {:ok, %{"suggestions" => list}} -> Enum.reject(list, &(&1["tag"] in book["tags"]))
      _ -> []
    end
  end

  # Every tag of the library, for the suggestions while a tag is typed.
  defp known_tags do
    case Rpc.call("tags.list", %{}) do
      {:ok, %{"roots" => roots}} -> roots |> Enum.flat_map(&tag_paths/1) |> Enum.sort()
      _ -> []
    end
  end

  defp tag_paths(node), do: [node["path"] | Enum.flat_map(node["children"] || [], &tag_paths/1)]

  # -- events

  @impl true
  def handle_event("status", %{"choice" => status}, socket),
    do: {:noreply, patch(socket, %{"readStatus" => status})}

  def handle_event("rating", %{"stars" => stars}, socket) do
    stars = String.to_integer(stars)

    {:noreply,
     patch(socket, %{"rating" => if(socket.assigns.book["rating"] == stars, do: nil, else: stars)})}
  end

  def handle_event("reading_list", _params, socket) do
    book = socket.assigns.book
    method = if book["readingListAt"], do: "readingList.remove", else: "readingList.add"
    {:noreply, act(socket, method, %{"id" => book["id"]})}
  end

  def handle_event("toggle_list", %{"list" => list}, socket) do
    book = socket.assigns.book

    method =
      if on_list?(book, %{"id" => list}), do: "lists.remove", else: "lists.add"

    {:noreply, act(socket, method, %{"list" => list, "ids" => [book["id"]]})}
  end

  def handle_event("new_list", %{"name" => name}, socket) do
    case Rpc.call("lists.create", %{"name" => String.trim(name)}) do
      {:ok, list} ->
        params = %{"list" => list["id"], "ids" => [socket.assigns.book["id"]]}
        socket = act(socket, "lists.add", params)
        {:noreply, assign(socket, topic_lists: topic_lists())}

      {:error, {_, message}} ->
        {:noreply, assign(socket, action_error: message)}
    end
  end

  def handle_event("add_tag", %{"tag" => tag}, socket) do
    case String.trim(tag) do
      "" -> {:noreply, socket}
      name -> {:noreply, set_tags(socket, socket.assigns.book["tags"] ++ [name])}
    end
  end

  def handle_event("remove_tag", %{"tag" => tag}, socket),
    do: {:noreply, set_tags(socket, List.delete(socket.assigns.book["tags"], tag))}

  def handle_event("suggest_tag", %{"tag" => tag}, socket),
    do: {:noreply, set_tags(socket, socket.assigns.book["tags"] ++ [tag])}

  def handle_event("edit", _params, socket) do
    {:noreply, assign(socket, editing: true, save_error: nil, draft: draft(socket.assigns.book))}
  end

  def handle_event("cancel", _params, socket),
    do: {:noreply, assign(socket, editing: false, save_error: nil)}

  def handle_event("draft", params, socket) do
    {:noreply,
     assign(socket, draft: Map.merge(socket.assigns.draft, Map.delete(params, "_target")))}
  end

  def handle_event("cite_key", _params, socket) do
    case Rpc.call("works.citeKeySuggest", %{"id" => socket.assigns.id}) do
      {:ok, %{"citeKey" => key}} when is_binary(key) ->
        {:noreply,
         assign(socket, draft: Map.put(socket.assigns.draft, "citeKey", key), save_error: nil)}

      {:ok, _} ->
        {:noreply,
         assign(socket, save_error: "No cite key can be built: the author is not known.")}

      {:error, {_, message}} ->
        {:noreply, assign(socket, save_error: message)}
    end
  end

  def handle_event("save", params, socket) do
    draft = Map.merge(socket.assigns.draft, Map.delete(params, "_target"))
    changes = changes(socket.assigns.book, draft)

    if changes == %{} do
      {:noreply, assign(socket, editing: false)}
    else
      case Rpc.call("works.patch", %{"id" => socket.assigns.id, "patch" => changes}) do
        {:ok, _} -> {:noreply, socket |> assign(editing: false, save_error: nil) |> reload()}
        {:error, {_, message}} -> {:noreply, assign(socket, draft: draft, save_error: message)}
      end
    end
  end

  def handle_event("link_query", %{"query" => query}, socket),
    do:
      {:noreply,
       assign(socket, link_found: find_works(query, socket.assigns.id), link_error: nil)}

  def handle_event("link_choose", %{"id" => id}, socket) do
    {:noreply,
     assign(socket, link_chosen: Enum.find(socket.assigns.link_found || [], &(&1["id"] == id)))}
  end

  def handle_event("link_cancel", _params, socket),
    do: {:noreply, assign(socket, link_chosen: nil)}

  def handle_event("link", params, socket) do
    note = String.trim(params["note"] || "")
    args = %{"id" => socket.assigns.id, "other" => socket.assigns.link_chosen["id"]}
    args = if note == "", do: args, else: Map.put(args, "note", note)

    case Rpc.call("works.link", args) do
      {:ok, %{"links" => list}} ->
        {:noreply,
         assign(socket, links: list, link_chosen: nil, link_found: nil, link_error: nil)}

      {:error, {_, message}} ->
        {:noreply, assign(socket, link_error: message)}
    end
  end

  def handle_event("save_note", %{"other" => other, "note" => note}, socket) do
    case Rpc.call("works.link", %{
           "id" => socket.assigns.id,
           "other" => other,
           "note" => String.trim(note)
         }) do
      {:ok, %{"links" => list}} -> {:noreply, assign(socket, links: list, link_error: nil)}
      {:error, {_, message}} -> {:noreply, assign(socket, link_error: message)}
    end
  end

  def handle_event("unlink", %{"id" => other}, socket) do
    case Rpc.call("works.unlink", %{"id" => socket.assigns.id, "other" => other}) do
      {:ok, %{"links" => list}} -> {:noreply, assign(socket, links: list, link_error: nil)}
      {:error, {_, message}} -> {:noreply, assign(socket, link_error: message)}
    end
  end

  def handle_event("web_link_add", %{"url" => url} = params, socket) do
    note = String.trim(params["note"] || "")
    args = %{"id" => socket.assigns.id, "url" => String.trim(url)}
    args = if note == "", do: args, else: Map.put(args, "note", note)
    web_link_call(socket, "works.link", args)
  end

  def handle_event("web_note_save", %{"url" => url, "note" => note}, socket) do
    web_link_call(socket, "works.link", %{
      "id" => socket.assigns.id,
      "url" => url,
      "note" => String.trim(note)
    })
  end

  def handle_event("web_unlink", %{"url" => url}, socket) do
    web_link_call(socket, "works.unlink", %{"id" => socket.assigns.id, "url" => url})
  end

  def handle_event("merge_query", %{"query" => query}, socket),
    do:
      {:noreply,
       assign(socket, merge_found: find_works(query, socket.assigns.id), merge_candidate: nil)}

  def handle_event("merge_pick", %{"id" => id}, socket),
    do:
      {:noreply,
       assign(socket,
         merge_candidate: Enum.find(socket.assigns.merge_found || [], &(&1["id"] == id))
       )}

  def handle_event("merge_cancel", _params, socket),
    do: {:noreply, assign(socket, merge_candidate: nil)}

  def handle_event("merge_confirm", _params, socket) do
    source = socket.assigns.merge_candidate

    case Rpc.call("works.merge", %{"id" => socket.assigns.id, "from" => source["id"]}) do
      {:ok, %{"movedFiles" => moved}} ->
        done =
          "Merged #{source["title"]} into this book: #{Format.plural(moved, "file", "files")} moved. This cannot be undone."

        {:noreply,
         socket
         |> assign(merge_done: done, merge_found: nil, merge_candidate: nil, action_error: nil)
         |> reload()}

      {:error, {_, message}} ->
        {:noreply, assign(socket, action_error: message, merge_candidate: nil)}
    end
  end

  def handle_event("delete_ask", _params, socket), do: {:noreply, assign(socket, deleting: true)}

  def handle_event("delete_cancel", _params, socket),
    do: {:noreply, assign(socket, deleting: false)}

  def handle_event("delete_confirm", _params, socket) do
    case Rpc.call("works.delete", %{"id" => socket.assigns.id}) do
      {:ok, _} -> {:noreply, push_navigate(socket, to: "/library")}
      {:error, {_, message}} -> {:noreply, assign(socket, deleting: false, action_error: message)}
    end
  end

  def handle_event("file_delete_ask", %{"id" => id}, socket),
    do: {:noreply, assign(socket, file_deleting: id, moving: nil)}

  def handle_event("file_delete_cancel", _params, socket),
    do: {:noreply, assign(socket, file_deleting: nil)}

  def handle_event("file_delete_confirm", _params, socket) do
    file = Enum.find(socket.assigns.book["files"], &(&1["id"] == socket.assigns.file_deleting))

    case Rpc.call("files.delete", %{"id" => file["id"]}) do
      {:ok, %{"workRemoved" => true}} ->
        {:noreply, push_navigate(socket, to: "/library")}

      {:ok, _} ->
        {:noreply,
         socket
         |> assign(
           file_deleting: nil,
           files_done: "Moved #{file["name"]} to the trash.",
           action_error: nil
         )
         |> reload()}

      {:error, {_, message}} ->
        {:noreply, assign(socket, file_deleting: nil, action_error: message)}
    end
  end

  def handle_event("move_start", %{"id" => id}, socket),
    do: {:noreply, assign(socket, moving: id, move_found: nil, file_deleting: nil)}

  def handle_event("move_cancel", _params, socket),
    do: {:noreply, assign(socket, moving: nil, move_found: nil)}

  def handle_event("move_query", %{"query" => query}, socket),
    do: {:noreply, assign(socket, move_found: find_works(query, socket.assigns.id))}

  def handle_event("move_to", %{"id" => target}, socket) do
    file = Enum.find(socket.assigns.book["files"], &(&1["id"] == socket.assigns.moving))
    to = Enum.find(socket.assigns.move_found || [], &(&1["id"] == target))

    move(
      socket,
      file,
      %{"id" => file["id"], "to" => target},
      "Moved #{file["name"]} to #{to["title"]}."
    )
  end

  def handle_event("move_new", _params, socket) do
    file = Enum.find(socket.assigns.book["files"], &(&1["id"] == socket.assigns.moving))

    move(
      socket,
      file,
      %{"id" => file["id"], "new" => true},
      "Made #{file["name"]} a work of its own."
    )
  end

  def handle_event("cancel_upload", %{"ref" => ref}, socket),
    do: {:noreply, cancel_upload(socket, :file, ref)}

  def handle_event("add_change", params, socket) do
    add = Map.take(params, ["replace", "notes", "carry"])
    {:noreply, assign(socket, add: add)}
  end

  def handle_event("add_file", params, socket) do
    add = Map.take(params, ["replace", "notes", "carry"])
    socket = assign(socket, add: add)

    results =
      consume_uploaded_entries(socket, :file, fn %{path: path}, entry ->
        {:ok, add_file(socket.assigns.id, path, entry.client_name, add)}
      end)

    case results do
      [] ->
        {:noreply, assign(socket, action_error: "Choose a file first.", files_done: nil)}

      [{:ok, result}] ->
        {:noreply,
         socket |> assign(action_error: nil, files_done: added_text(result), add: %{}) |> reload()}

      [{:error, message}] ->
        {:noreply, assign(socket, action_error: message, files_done: nil)}
    end
  end

  def handle_event("convert_pick", %{"file" => file}, socket),
    do: {:noreply, assign(socket, convert_file: file)}

  def handle_event("convert", _params, socket) do
    book = socket.assigns.book
    pdfs = pdf_files(book)
    args = %{"id" => book["id"], "replace" => has_epub?(book)}

    args =
      if length(pdfs) > 1,
        do: Map.put(args, "file", socket.assigns.convert_file || hd(pdfs)["id"]),
        else: args

    case Rpc.call("works.convert", args, timeout: 600_000) do
      {:ok, out} ->
        text =
          if out["replaced"],
            do:
              "Converted #{out["source"]} to #{out["file"]} and moved the old #{out["replaced"]} to the trash.",
            else: "Converted #{out["source"]} to #{out["file"]}."

        {:noreply, socket |> assign(files_done: text, action_error: nil) |> reload()}

      {:error, {_, message}} ->
        {:noreply, assign(socket, action_error: message)}
    end
  end

  def handle_event("online_start", _params, socket),
    do:
      {:noreply,
       online(assign(socket, online_overwrite: false, online_pick: nil, online_done: nil))}

  def handle_event("online_pick", %{"number" => n}, socket),
    do: {:noreply, online(assign(socket, online_pick: String.to_integer(n)))}

  def handle_event("online_overwrite", _params, socket),
    do: {:noreply, online(assign(socket, online_overwrite: !socket.assigns.online_overwrite))}

  def handle_event("online_cancel", _params, socket),
    do: {:noreply, assign(socket, online: nil, online_pick: nil)}

  def handle_event("online_apply", _params, socket) do
    case Rpc.call("works.enrichApply", online_args(socket), timeout: 120_000) do
      {:ok, out} ->
        fields =
          if out["fields"] == [], do: "nothing to change", else: Enum.join(out["fields"], ", ")

        cover = if out["cover"], do: ". Cover saved as #{out["cover"]}", else: ""

        {:noreply,
         socket
         |> assign(
           online: nil,
           online_pick: nil,
           online_done: "Updated: #{fields}#{cover}",
           action_error: nil
         )
         |> reload()}

      {:error, {_, message}} ->
        {:noreply, assign(socket, action_error: message)}
    end
  end

  def handle_event("note_" <> _ = event, params, socket),
    do: {:noreply, Notes.handle(event, params, socket)}

  def handle_event("send_to_kindle", %{"id" => file_id}, %{assigns: %{sending: nil}} = socket) do
    book = socket.assigns.book

    case Enum.find(Kindle.sendable(book["files"]), &(&1["id"] == file_id)) do
      nil ->
        {:noreply, socket}

      file ->
        {:noreply,
         socket
         |> assign(sending: file_id, sent: nil, action_error: nil)
         |> start_async(:send_to_kindle, fn -> {file["name"], Kindle.send_file(book, file)} end)}
    end
  end

  def handle_event("send_to_kindle", _params, socket), do: {:noreply, socket}

  def handle_event("upload_to_drive", %{"id" => file_id}, %{assigns: %{uploading: nil}} = socket) do
    case Enum.find(socket.assigns.book["files"], &(&1["id"] == file_id)) do
      nil ->
        {:noreply, socket}

      file ->
        {:noreply,
         socket
         |> assign(uploading: file_id, sent: nil, action_error: nil)
         |> start_async(:upload_to_drive, fn -> {file["name"], Drive.upload_file(file)} end)}
    end
  end

  def handle_event("upload_to_drive", _params, socket), do: {:noreply, socket}

  def handle_event("review_change", %{"review" => text}, socket),
    do: {:noreply, assign(socket, review_draft: text, review_done: nil, review_error: nil)}

  def handle_event("review_save", %{"review" => text}, socket) do
    case Rpc.call("reviews.save", %{"id" => socket.assigns.id, "content" => text}) do
      {:ok, _} ->
        done = if String.trim(text) == "", do: "Review removed", else: "Review saved"

        {:noreply,
         socket
         |> reload()
         |> assign(review: text, review_draft: text, review_done: done, review_error: nil)}

      {:error, {kind, message}} ->
        {:noreply,
         assign(socket, review_error: Format.error_text(kind, message), review_done: nil)}
    end
  end

  def handle_event("tab", %{"tab" => tab}, socket),
    do: {:noreply, push_patch(socket, to: "/works/#{socket.assigns.id}?tab=#{tab}")}

  @impl true
  def handle_async(:upload_to_drive, result, socket) do
    socket = assign(socket, uploading: nil)

    case result do
      {:ok, {name, {:ok, destination}}} ->
        {:noreply, assign(socket, sent: "Uploaded #{name} to #{destination}.")}

      {:ok, {_name, {:error, message}}} ->
        {:noreply, assign(socket, action_error: message)}

      {:exit, _reason} ->
        {:noreply, assign(socket, action_error: "The file could not be uploaded.")}
    end
  end

  def handle_async(:send_to_kindle, result, socket) do
    socket = assign(socket, sending: nil)

    case result do
      {:ok, {name, {:ok, address}}} ->
        {:noreply, assign(socket, sent: "Sent #{name} to #{address}.")}

      {:ok, {_name, {:error, message}}} ->
        {:noreply, assign(socket, action_error: message)}

      {:exit, _reason} ->
        {:noreply, assign(socket, action_error: "The message could not be sent.")}
    end
  end

  defp patch(socket, changes),
    do: act(socket, "works.patch", %{"id" => socket.assigns.id, "patch" => changes})

  defp set_tags(socket, tags),
    do: act(socket, "works.setTags", %{"id" => socket.assigns.id, "tags" => tags})

  defp act(socket, method, params) do
    case Rpc.call(method, params) do
      {:ok, _} -> socket |> assign(action_error: nil) |> reload()
      {:error, {_, message}} -> assign(socket, action_error: message)
    end
  end

  # -- files, conversion, details from the internet

  defp move(socket, file, args, done) do
    case Rpc.call("files.move", args) do
      {:ok, %{"workRemoved" => true, "target" => target}} ->
        {:noreply, push_navigate(socket, to: "/works/#{target}")}

      {:ok, _} ->
        {:noreply,
         socket
         |> assign(moving: nil, move_found: nil, files_done: done, action_error: nil)
         |> reload()}

      {:error, {_, message}} ->
        {:noreply, assign(socket, action_error: message, moving: nil) |> tap(fn _ -> file end)}
    end
  end

  defp add_file(id, path, client_name, add) do
    ShelfWeb.Upload.with_copy(path, client_name, fn copy ->
      replace = blank_to_nil(add["replace"])

      args = %{
        "id" => id,
        "path" => copy,
        "role" => if(add["notes"] == "true" and replace == nil, do: "notes", else: "book")
      }

      args =
        if replace,
          do: Map.merge(args, %{"replace" => replace, "carryNotes" => add["carry"] == "true"}),
          else: args

      case Rpc.call("works.addFile", args, timeout: 300_000) do
        {:ok, out} -> {:ok, out}
        {:error, {_, message}} -> {:error, message}
      end
    end)
  end

  # shelf leaves "replaced" out when no file was replaced.
  defp added_text(%{"replaced" => old, "file" => file}) when is_binary(old),
    do: "Added #{file} and moved #{old} to the trash."

  defp added_text(%{"file" => file}), do: "Added #{file}."

  defp pdf_files(book),
    do: Enum.filter(book["files"], &(&1["format"] == "pdf" and &1["role"] == "book"))

  defp has_epub?(book),
    do: Enum.any?(book["files"], &(&1["format"] == "epub" and &1["role"] == "book"))

  defp online_args(socket) do
    args = %{"id" => socket.assigns.id, "overwrite" => socket.assigns.online_overwrite}

    if socket.assigns.online_pick,
      do: Map.put(args, "pick", socket.assigns.online_pick),
      else: args
  end

  defp online(socket) do
    case Rpc.call("works.enrich", online_args(socket), timeout: 120_000) do
      {:ok, preview} -> assign(socket, online: preview, action_error: nil)
      {:error, {_, message}} -> assign(socket, online: nil, action_error: message)
    end
  end

  # -- the edit form

  defp draft(book) do
    %{
      "title" => book["title"],
      "subtitle" => book["subtitle"] || "",
      "language" => book["language"] || "",
      "year" => to_text(book["year"]),
      "publisher" => book["publisher"] || "",
      "edition" => book["edition"] || "",
      "citeKey" => book["citeKey"] || "",
      "series" => book["series"] || "",
      "seriesIndex" => to_text(book["seriesIndex"]),
      "isbn" => book["isbn13"] || "",
      "authors" => Enum.join(book["authors"], "\n"),
      "description" => book["description"] || ""
    }
  end

  defp to_text(nil), do: ""
  defp to_text(n) when is_float(n) and trunc(n) == n, do: Integer.to_string(trunc(n))
  defp to_text(n), do: to_string(n)

  # Only what changed. A number goes as a number, so that shelf checks its range; anything else as it is, so that
  # shelf says what is wrong.
  defp changes(book, draft) do
    text_changes =
      for {key, was} <- [
            {"subtitle", book["subtitle"]},
            {"language", book["language"]},
            {"publisher", book["publisher"]},
            {"series", book["series"]},
            {"edition", book["edition"]},
            {"citeKey", book["citeKey"]},
            {"isbn", book["isbn13"]},
            {"description", book["description"]}
          ],
          (was || "") != String.trim(draft[key] || ""),
          into: %{},
          do: {key, blank_to_nil(draft[key])}

    number_changes =
      for {key, was} <- [{"year", book["year"]}, {"seriesIndex", book["seriesIndex"]}],
          to_text(was) != String.trim(draft[key] || ""),
          into: %{},
          do: {key, as_number(draft[key])}

    title = if draft["title"] != book["title"], do: %{"title" => draft["title"]}, else: %{}

    authors =
      draft["authors"]
      |> String.split("\n")
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))

    authors = if authors != book["authors"], do: %{"authors" => authors}, else: %{}

    Enum.reduce([text_changes, number_changes, title, authors], %{}, &Map.merge/2)
  end

  defp blank_to_nil(text), do: if(String.trim(text || "") == "", do: nil, else: String.trim(text))

  defp as_number(text) do
    case String.trim(text || "") do
      "" -> nil
      t -> if t =~ ~r/^-?\d+(\.\d+)?$/, do: parse_number(t), else: t
    end
  end

  defp parse_number(t),
    do: if(String.contains?(t, "."), do: String.to_float(t), else: String.to_integer(t))

  # -- tabs

  defp tabs(book, similar, links, notes) do
    [
      if(book["description"], do: {"description", "Description"}),
      if(book["toc"] != [] and toc_file(book), do: {"contents", "Contents"}),
      {"files", "Files (#{length(book["files"])})"},
      if(notes != [], do: {"notes", "Highlights and notes (#{length(notes)})"}),
      if(similar != [], do: {"similar", "Similar books (#{length(similar)})"}),
      {"review", "Review"},
      {"links", if(links == [], do: "Links", else: "Links (#{length(links)})")},
      {"manage", "Manage"}
    ]
    |> Enum.reject(&is_nil/1)
  end

  defp active_tab(tabs, chosen) do
    if Enum.any?(tabs, fn {id, _} -> id == chosen end), do: chosen, else: elem(hd(tabs), 0)
  end

  defp read_file(book) do
    Enum.find(book["files"], &(&1["id"] == book["readFile"])) ||
      Enum.find(book["files"], &(&1["role"] == "book")) || List.first(book["files"])
  end

  # The contents belong to one file; its locations say which kind: epubcfi(...) for an EPUB, page=N for a PDF.
  defp toc_file(book) do
    files = book["files"]
    books = Enum.filter(files, &(&1["role"] == "book"))

    epub? =
      Enum.find_value(
        book["toc"],
        false,
        &(&1["location"] && String.starts_with?(&1["location"], "epubcfi("))
      )

    if epub?,
      do: Enum.find(books, &(&1["format"] == "epub")),
      else: Enum.find(books, &(&1["format"] == "pdf")) || List.first(books) || List.first(files)
  end

  defp resume_text("page=" <> n), do: "Page #{n}"
  defp resume_text(_), do: "Where you stopped"

  # -- the page

  @impl true
  def render(%{missing: true} = assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <section class="py-8">
        <h1 class="text-2xl font-semibold">This book is not in the library</h1>
        <p><a href="/library" class="link">Back to the library</a></p>
      </section>
    </Layouts.app>
    """
  end

  def render(%{book: nil} = assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <p :if={@load_error} role="alert" class="alert alert-error">{@load_error}</p>
    </Layouts.app>
    """
  end

  def render(assigns) do
    tabs = tabs(assigns.book, assigns.similar, assigns.links ++ assigns.web_links, assigns.notes)

    assigns =
      assign(assigns,
        tabs: tabs,
        active: active_tab(tabs, assigns.tab),
        read_file: read_file(assigns.book),
        sendable: if(assigns.kindle, do: Kindle.sendable(assigns.book["files"]), else: []),
        drive_file: if(assigns.drive, do: Drive.preferred(assigns.book["files"])),
        fields: @fields,
        toc_file: toc_file(assigns.book)
      )

    ~H"""
    <Layouts.app flash={@flash}>
      <div class="grid gap-8 md:grid-cols-[13rem_minmax(0,1fr)]">
        <aside class="grid grid-cols-[7rem_minmax(0,1fr)] items-start gap-x-4 gap-y-3 md:block md:space-y-3">
          <div class="row-span-5">
            <.cover book={@book} />
          </div>
          <div :if={@read_file}>
            <a
              href={Format.read_link(@read_file["id"])}
              aria-label={if @read_file["progress"], do: "Continue reading", else: "Read"}
              class="btn btn-primary w-full"
            >
              {if @read_file["progress"], do: "Continue reading", else: "Read"}
            </a>
            <p :if={@read_file["progress"]} class="mt-1 text-sm opacity-70">
              {resume_text(@read_file["progress"]["locator"])}
            </p>
          </div>
          <a
            :if={@book["sourceUrl"]}
            href={@book["sourceUrl"]}
            target="_blank"
            rel="noopener noreferrer"
            aria-label="Open online"
            class={["btn w-full", (@read_file && "btn-sm") || "btn-primary"]}
          >
            Open online
          </a>
          <button
            :if={@sendable != []}
            type="button"
            phx-click="send_to_kindle"
            phx-value-id={hd(@sendable)["id"]}
            disabled={@sending != nil}
            aria-label="Send to Kindle"
            class="btn btn-sm w-full"
          >
            {if @sending, do: "Sending…", else: "Send to Kindle"}
          </button>
          <button
            :if={@drive_file}
            type="button"
            phx-click="upload_to_drive"
            phx-value-id={@drive_file["id"]}
            disabled={@uploading != nil}
            aria-label="Upload to Drive"
            class="btn btn-sm w-full"
          >
            {if @uploading, do: "Uploading…", else: "Upload to Drive"}
          </button>
          <div class="join w-full" role="group" aria-label="Reading status">
            <button
              :for={
                {value, label} <- [{"unread", "Unread"}, {"reading", "Reading"}, {"read", "Finished"}]
              }
              type="button"
              phx-click="status"
              phx-value-choice={value}
              aria-label={label}
              aria-pressed={to_string(@book["readStatus"] == value)}
              class={["btn btn-sm join-item flex-1", @book["readStatus"] == value && "btn-active"]}
            >{label}</button>
          </div>
          <button
            type="button"
            phx-click="reading_list"
            disabled={@book["readStatus"] == "read"}
            aria-label={
              if @book["readingListAt"], do: "On the reading list", else: "Add to reading list"
            }
            aria-pressed={to_string(@book["readingListAt"] != nil)}
            class="btn btn-sm w-full"
          >
            {if @book["readingListAt"], do: "On the reading list", else: "Add to reading list"}
          </button>
          <fieldset class="space-y-1">
            <legend class="text-sm font-semibold">Topic lists</legend>
            <label :for={list <- @topic_lists} class="flex items-center gap-2 text-sm">
              <input
                type="checkbox"
                class="checkbox checkbox-sm"
                phx-click="toggle_list"
                phx-value-list={list["id"]}
                checked={on_list?(@book, list)}
                aria-label={"List #{list["name"]}"}
              />
              <a href={"/reading-list/#{list["id"]}"} class="link">{list["name"]}</a>
            </label>
            <form id="work-new-list" phx-submit="new_list" class="flex gap-1">
              <input
                type="text"
                name="name"
                maxlength="60"
                required
                placeholder="New list"
                aria-label="Name of the new list"
                class="input input-bordered input-sm min-w-0 flex-1"
              />
              <button type="submit" class="btn btn-sm" aria-label="Create list">Add</button>
            </form>
          </fieldset>
          <div role="group" aria-label="Rating" class="rating-stars flex gap-0.5">
            <button
              :for={stars <- 1..5}
              type="button"
              phx-click="rating"
              phx-value-stars={stars}
              aria-label={if stars == 1, do: "1 star", else: "#{stars} stars"}
              aria-pressed={to_string(@book["rating"] == stars)}
              class={[
                "star text-2xl leading-none",
                (@book["rating"] || 0) >= stars && "star-on"
              ]}
            >★</button>
          </div>
        </aside>

        <div class="min-w-0 space-y-5">
          <header class="space-y-1">
            <h1 class="text-2xl font-semibold">{@book["title"]}</h1>
            <p :if={@book["subtitle"]} class="font-serif text-xl opacity-80">{@book["subtitle"]}</p>
            <p class="text-lg">{Format.author_line(@book["authors"])}</p>
          </header>

          <p :if={@action_error} role="alert" class="alert alert-error">{@action_error}</p>
          <p :if={@sent} role="status" class="alert">{@sent}</p>

          <form
            :if={@editing}
            id="edit-form"
            phx-change="draft"
            phx-submit="save"
            class="grid gap-3 md:grid-cols-2"
          >
            <p :if={@save_error} role="alert" class="alert alert-error md:col-span-2">
              {@save_error}
            </p>
            <%= for {key, label, wide} <- @fields do %>
              <label class={["grid gap-1 text-sm", wide && "md:col-span-2"]}>
                <span>{label}</span>
                <input type="text" name={key} value={@draft[key]} class="input input-bordered w-full" />
              </label>
              <button
                :if={key == "citeKey"}
                type="button"
                phx-click="cite_key"
                aria-label="Generate cite key"
                class="btn btn-sm self-end"
              >Generate cite key</button>
            <% end %>
            <label class="grid gap-1 text-sm md:col-span-2">
              <span>Authors (one to a line)</span>
              <textarea name="authors" rows="3" class="textarea textarea-bordered w-full">{@draft["authors"]}</textarea>
            </label>
            <label class="grid gap-1 text-sm md:col-span-2">
              <span>Description</span>
              <textarea name="description" rows="5" class="textarea textarea-bordered w-full">{@draft["description"]}</textarea>
            </label>
            <div class="flex gap-2 md:col-span-2">
              <button type="submit" class="btn btn-primary" aria-label="Save">Save</button>
              <button type="button" phx-click="cancel" class="btn" aria-label="Cancel">Cancel</button>
            </div>
          </form>

          <div :if={!@editing} class="space-y-4">
            <dl class="facts">
              <.fact :if={@book["year"]} label="Year">{@book["year"]}</.fact>
              <.fact :if={@book["language"]} label="Language">{@book["language"]}</.fact>
              <.fact :if={@book["publisher"]} label="Publisher">{@book["publisher"]}</.fact>
              <.fact :if={@book["series"]} label="Series">
                {@book["series"]}{if @book["seriesIndex"], do: " #{to_text(@book["seriesIndex"])}"}
              </.fact>
              <.fact :if={@book["edition"]} label="Edition">{@book["edition"]}</.fact>
              <.fact :if={@book["citeKey"]} label="Cite key">{@book["citeKey"]}</.fact>
              <.fact :if={@book["isbn13"]} label="ISBN">{@book["isbn13"]}</.fact>
              <.fact label="Work ID">
                <span class="font-mono text-sm break-all">{@book["id"]}</span>
              </.fact>
            </dl>
            <div class="flex flex-wrap gap-2">
              <button type="button" phx-click="edit" aria-label="Edit details" class="btn btn-sm">
                <.icon name="hero-pencil-square-micro" class="size-4" /> Edit details
              </button>
              <button
                :if={!@online}
                type="button"
                phx-click="online_start"
                aria-label="Load details from the internet"
                class="btn btn-sm"
              >
                <.icon name="hero-globe-alt-micro" class="size-4" /> Load details from the internet
              </button>
            </div>
          </div>

          <section :if={@online || @online_done} class="panel space-y-3 p-4">
            <h2 class="text-lg font-semibold">Details from the internet</h2>
            <p :if={@online_done} role="status" class="alert">{@online_done}</p>
            <div :if={@online && @online["candidates"] != []} class="space-y-2">
              <p>{length(@online["candidates"])} books match. Which one is this?</p>
              <ul aria-label="Matching books" class="space-y-1">
                <li :for={c <- @online["candidates"]}>
                  <span>{c["title"]}</span>
                  <span class="opacity-70">{Format.author_line(c["authors"])}{if c["publisher"],
                    do: ", #{c["publisher"]}"}{if c["year"], do: " (#{c["year"]})"}</span>
                  <button
                    type="button"
                    class="btn btn-xs"
                    phx-click="online_pick"
                    phx-value-number={c["number"]}
                    aria-label={"Use candidate #{c["number"]}"}
                  >Use this one</button>
                </li>
              </ul>
              <button
                type="button"
                class="btn btn-sm"
                phx-click="online_cancel"
                aria-label="Cancel online details"
              >Cancel</button>
            </div>
            <div :if={@online && @online["candidates"] == []} class="space-y-2">
              <p class="opacity-70">
                Details from {@online["source"]} (matched by {@online["match"]})
              </p>
              <p :for={w <- @online["warnings"] || []} class="opacity-70">{w}</p>
              <dl :if={@online["changes"] != []} class="grid grid-cols-[8rem_minmax(0,1fr)] gap-y-1">
                <%= for change <- @online["changes"] do %>
                  <dt class="opacity-70">
                    {if change["field"] == "isbn", do: "ISBN", else: change["field"]}
                  </dt>
                  <dd>
                    {if change["action"] == "overwrite",
                      do: "#{change["before"]} → #{change["after"]}",
                      else: change["after"]}
                  </dd>
                <% end %>
              </dl>
              <p :if={@online["changes"] == []}>Nothing to add.</p>
              <p :if={@online["kept"] != []} class="opacity-70">
                Kept: {Enum.map_join(
                  @online["kept"],
                  "; ",
                  &"#{&1["field"]} #{&1["current"]} (online: #{&1["online"]})"
                )}
              </p>
              <div class="flex gap-2">
                <button
                  type="button"
                  class="btn btn-sm"
                  phx-click="online_overwrite"
                  aria-label="Overwrite details that are already set"
                  aria-pressed={to_string(@online_overwrite)}
                >Overwrite details that are already set</button>
                <button
                  :if={@online["changes"] != []}
                  type="button"
                  class="btn btn-sm btn-primary"
                  phx-click="online_apply"
                  aria-label="Take over"
                >Take over</button>
                <button
                  type="button"
                  class="btn btn-sm"
                  phx-click="online_cancel"
                  aria-label="Cancel online details"
                >Cancel</button>
              </div>
            </div>
          </section>

          <section>
            <h2 class="text-lg font-semibold">Tags</h2>
            <ul aria-label="Tags" class="my-2 flex flex-wrap gap-2">
              <li :for={tag <- @book["tags"]} class="badge badge-lg gap-1">
                <span>{tag}</span>
                <button
                  type="button"
                  phx-click="remove_tag"
                  phx-value-tag={tag}
                  aria-label={"Remove tag #{tag}"}
                >×</button>
              </li>
            </ul>
            <form id="tag-form" phx-submit="add_tag" phx-hook="TagPick">
              <input
                type="text"
                name="tag"
                aria-label="Add a tag"
                placeholder="Add a tag"
                autocomplete="off"
                list="known-tags"
                class="input input-bordered input-sm w-full max-w-xs"
              />
              <datalist id="known-tags">
                <option :for={tag <- @known_tags -- @book["tags"]} value={tag} />
              </datalist>
            </form>
            <div :if={@offered != []} class="mt-2">
              <h3 class="text-sm opacity-70">Suggested tags</h3>
              <ul aria-label="Suggested tags" class="flex flex-wrap gap-2">
                <li :for={s <- @offered}>
                  <button
                    type="button"
                    phx-click="suggest_tag"
                    phx-value-tag={s["tag"]}
                    aria-label={"Add tag #{s["tag"]}"}
                    title={"In #{s["works"]} of the most similar books"}
                    class="btn btn-xs"
                  >+ {s["tag"]}</button>
                </li>
              </ul>
            </div>
          </section>

          <div>
            <div role="tablist" aria-label="The book" class="tabs tabs-border">
              <button
                :for={{id, label} <- @tabs}
                type="button"
                role="tab"
                id={"tab-#{id}"}
                aria-selected={to_string(id == @active)}
                phx-click="tab"
                phx-value-tab={id}
                class={["tab", id == @active && "tab-active"]}
              >{label}</button>
            </div>
            <div role="tabpanel" class="pt-4">
              <p
                :if={@active == "description"}
                class="max-w-prose whitespace-pre-line leading-relaxed"
              >
                {@book["description"]}
              </p>

              <nav :if={@active == "contents"} aria-label="Table of contents" class="toc max-w-2xl">
                <ol>
                  <li
                    :for={entry <- @book["toc"]}
                    style={"padding-left: #{max(entry["level"] - 1, 0) * 1.25}rem"}
                  >
                    <a
                      :if={entry["location"]}
                      href={Format.read_link(@toc_file["id"], entry["location"])}
                      aria-label={entry["title"]}
                      class="link"
                    >{entry["title"]}</a>
                    <span :if={!entry["location"]}>{entry["title"]}</span>
                  </li>
                </ol>
              </nav>

              <div :if={@active == "review"} class="space-y-3">
                <p :if={@review_done} role="status" class="alert">{@review_done}</p>
                <p :if={@review_error} role="alert" class="alert alert-error">{@review_error}</p>
                <div class="grid gap-4 md:grid-cols-2">
                  <form
                    id="review-form"
                    phx-change="review_change"
                    phx-submit="review_save"
                    class="space-y-2"
                  >
                    <label for="review-text" class="font-medium">Review (Markdown)</label>
                    <textarea
                      id="review-text"
                      name="review"
                      rows="16"
                      class="textarea textarea-bordered w-full font-mono"
                      phx-debounce="300"
                    >{@review_draft}</textarea>
                    <button
                      type="submit"
                      aria-label="Save review"
                      class="btn btn-primary btn-sm"
                    >Save</button>
                  </form>
                  <div>
                    <h3 class="font-medium">Preview</h3>
                    <div id="review-preview" class="prose max-w-none">
                      {ShelfWeb.Markdown.note(@review_draft)}
                    </div>
                  </div>
                </div>
              </div>

              <div :if={@active == "files"} class="space-y-5">
                <p :if={@files_done} role="status" class="alert">{@files_done}</p>
                <table aria-label="Files" class="table">
                  <thead>
                    <tr>
                      <th>Name</th><th>Format</th><th>Size</th><th>Pages</th><th>
                        <span class="sr-only">Actions</span>
                      </th>
                    </tr>
                  </thead>
                  <tbody>
                    <%= for file <- @book["files"] do %>
                      <tr>
                        <td>
                          {file["name"]}<span :if={file["role"] == "notes"} class="opacity-70"> (notes file)</span>
                        </td>
                        <td>{file["format"]}</td>
                        <td>{Format.bytes(file["sizeBytes"])}</td>
                        <td>{if file["pages"], do: "#{file["pages"]} pages"}</td>
                        <td class="space-x-2">
                          <a
                            :if={file["format"] in ["epub", "pdf", "md"]}
                            href={Format.read_link(file["id"])}
                            aria-label={"Read #{file["name"]}"}
                            class="link"
                          >Read</a>
                          <a
                            href={"/files/#{file["id"]}?download=true"}
                            aria-label={"Download #{file["name"]}"}
                            class="link"
                          >Download</a>
                          <button
                            :if={file in @sendable}
                            type="button"
                            class="btn btn-xs"
                            phx-click="send_to_kindle"
                            phx-value-id={file["id"]}
                            disabled={@sending != nil}
                            aria-label={"Send #{file["name"]} to Kindle"}
                          >Send to Kindle</button>
                          <button
                            :if={@drive}
                            type="button"
                            class="btn btn-xs"
                            phx-click="upload_to_drive"
                            phx-value-id={file["id"]}
                            disabled={@uploading != nil}
                            aria-label={"Upload #{file["name"]} to Drive"}
                          >Upload to Drive</button>
                          <button
                            type="button"
                            class="btn btn-xs"
                            phx-click="move_start"
                            phx-value-id={file["id"]}
                            aria-label={"Move #{file["name"]}"}
                          >Move</button>
                          <button
                            type="button"
                            class="btn btn-xs"
                            phx-click="file_delete_ask"
                            phx-value-id={file["id"]}
                            aria-label={"Delete #{file["name"]}"}
                          >Delete</button>
                        </td>
                      </tr>
                      <tr :if={@moving == file["id"]}>
                        <td colspan="5" class="space-y-2">
                          <p>
                            Move {file["name"]} to which work? Reading position and notes go with it.{if length(
                                                                                                           @book[
                                                                                                             "files"
                                                                                                           ]
                                                                                                         ) ==
                                                                                                           1,
                                                                                                         do:
                                                                                                           " It is the last file, so this book goes too."} shelf undo brings it back.
                          </p>
                          <form id="move-search" phx-change="move_query" phx-submit="move_query">
                            <input
                              type="search"
                              name="query"
                              aria-label="Find the work to move the file to"
                              placeholder="Find a work"
                              phx-debounce="200"
                              autocomplete="off"
                              class="input input-bordered input-sm"
                            />
                          </form>
                          <p :if={@move_found == []} class="opacity-70">No other work found.</p>
                          <ul
                            :if={@move_found not in [nil, []]}
                            aria-label="Works to move the file to"
                          >
                            <li :for={item <- @move_found}>
                              <a href={"/works/#{item["id"]}"} aria-label={item["title"]} class="link">{item[
                                "title"
                              ]}</a>
                              <span class="opacity-70">{Format.author_line(item["authors"])}{if item[
                                                                                                  "year"
                                                                                                ],
                                                                                                do:
                                                                                                  " (#{item["year"]})"}</span>
                              <button
                                type="button"
                                class="btn btn-xs"
                                phx-click="move_to"
                                phx-value-id={item["id"]}
                                aria-label={"Move here #{item["title"]}"}
                              >Move here</button>
                            </li>
                          </ul>
                          <button
                            :if={length(@book["files"]) > 1}
                            type="button"
                            class="btn btn-sm"
                            phx-click="move_new"
                            aria-label="Make it a work of its own"
                          >Make it a work of its own</button>
                          <button
                            type="button"
                            class="btn btn-sm"
                            phx-click="move_cancel"
                            aria-label="Cancel move"
                          >Cancel</button>
                        </td>
                      </tr>
                      <tr :if={@file_deleting == file["id"]}>
                        <td colspan="5" class="space-x-2">
                          <span>Move {file["name"]} to the trash?{if length(@book["files"]) == 1,
                            do: " It is the last file, so the book goes too."} shelf undo brings it back.</span>
                          <button
                            type="button"
                            class="btn btn-sm btn-error"
                            phx-click="file_delete_confirm"
                            aria-label="Confirm delete file"
                          >Confirm</button>
                          <button
                            type="button"
                            class="btn btn-sm"
                            phx-click="file_delete_cancel"
                            aria-label="Cancel delete file"
                          >Cancel</button>
                        </td>
                      </tr>
                    <% end %>
                  </tbody>
                </table>

                <section :if={pdf_files(@book) != []} class="space-y-2">
                  <h3 class="text-lg font-semibold">Make an EPUB</h3>
                  <p class="opacity-70">
                    A reflowable EPUB of the PDF, for example for a Kindle. It is made by the converter that is set in the config (convert.command) and joins this work; shelf undo brings the old state back.
                  </p>
                  <form :if={length(pdf_files(@book)) > 1} id="convert-form" phx-change="convert_pick">
                    <select
                      name="file"
                      aria-label="PDF to convert"
                      class="select select-bordered select-sm"
                    >
                      <option
                        :for={f <- pdf_files(@book)}
                        value={f["id"]}
                        selected={f["id"] == @convert_file}
                      >
                        {f["name"]}
                      </option>
                    </select>
                  </form>
                  <button
                    type="button"
                    class="btn btn-sm"
                    phx-click="convert"
                    aria-label={
                      if has_epub?(@book), do: "Convert to EPUB again", else: "Convert to EPUB"
                    }
                  >
                    {if has_epub?(@book), do: "Convert to EPUB again", else: "Convert to EPUB"}
                  </button>
                </section>

                <section aria-label="Add a file" class="panel space-y-4 p-5">
                  <header class="space-y-1">
                    <h3 class="text-lg font-semibold">Add a file</h3>
                    <p class="max-w-prose text-sm opacity-70">
                      A new version of this book, or another format. The file joins this work whatever its own metadata says.
                    </p>
                  </header>
                  <form id="add-form" phx-change="add_change" phx-submit="add_file" class="space-y-4">
                    <.upload_zone
                      upload={@uploads.file}
                      label="File to add"
                      hint="Another format, a new version or a notes file."
                    />
                    <div class="grid gap-3 sm:grid-cols-2">
                      <label class="grid gap-1 text-sm">
                        Replaces
                        <select
                          name="replace"
                          aria-label="Replaces"
                          class="select select-bordered w-full"
                        >
                          <option value="">Nothing, keep all files</option>
                          <option
                            :for={f <- @book["files"]}
                            value={f["id"]}
                            selected={@add["replace"] == f["id"]}
                          >
                            {f["name"]}
                          </option>
                        </select>
                      </label>
                      <div class="grid content-end gap-2 text-sm">
                        <label class="flex items-center gap-2">
                          <input
                            type="checkbox"
                            name="notes"
                            value="true"
                            checked={@add["notes"] == "true"}
                            disabled={blank_to_nil(@add["replace"]) != nil}
                            aria-label="This is a notes file"
                            class="checkbox checkbox-sm checkbox-primary"
                          />
                          <span>This is a notes file</span>
                        </label>
                        <label :if={blank_to_nil(@add["replace"])} class="flex items-center gap-2">
                          <input
                            type="checkbox"
                            name="carry"
                            value="true"
                            checked={@add["carry"] == "true"}
                            aria-label="Take over reading position and notes"
                            class="checkbox checkbox-sm checkbox-primary"
                          />
                          <span>Take over reading position and notes</span>
                        </label>
                      </div>
                    </div>
                    <div class="border-t border-base-300 pt-4">
                      <button
                        type="submit"
                        class="btn btn-primary"
                        aria-label="Add file"
                        disabled={Enum.any?(@uploads.file.entries, &(!&1.valid?))}
                      >
                        Add file
                      </button>
                    </div>
                  </form>
                </section>
              </div>

              <Notes.note_list
                :if={@active == "notes"}
                notes={@notes}
                loaded={@notes_loaded}
                error={@notes_error}
                editing={@note_editing}
                names={@note_names}
                href={&Format.read_link(&1["file"], &1["locator"])}
              />

              <ul :if={@active == "similar"} aria-label="Similar books" class="space-y-1">
                <li :for={item <- @similar}>
                  <a href={"/works/#{item["id"]}"} aria-label={item["title"]} class="link">{item[
                    "title"
                  ]}</a>
                  <span class="opacity-70">{Format.author_line(item["authors"])}{if item["year"],
                    do: " (#{item["year"]})"}</span>
                </li>
              </ul>

              <div :if={@active == "links"} class="space-y-4">
                <p :if={@links == []} class="opacity-70">
                  No links yet. Link works that belong together: the same topic, a sequel, a reply.
                </p>
                <ul :if={@links != []} aria-label="Links" class="space-y-3">
                  <li :for={link <- @links}>
                    <div>
                      <a href={"/works/#{link["id"]}"} aria-label={link["title"]} class="link">{link[
                        "title"
                      ]}</a>
                      <span class="opacity-70">{Format.author_line(link["authors"])}{if link["year"],
                        do: " (#{link["year"]})"}</span>
                    </div>
                    <form id={"note-#{link["id"]}"} phx-submit="save_note" class="mt-1 flex gap-2">
                      <input type="hidden" name="other" value={link["id"]} />
                      <input
                        type="text"
                        name="note"
                        value={link["note"]}
                        aria-label="Note"
                        maxlength="200"
                        placeholder="Why do these belong together?"
                        class="input input-bordered input-sm flex-1"
                      />
                      <button
                        type="submit"
                        class="btn btn-sm"
                        aria-label={"Save note #{link["title"]}"}
                      >Save note</button>
                      <button
                        type="button"
                        class="btn btn-sm"
                        phx-click="unlink"
                        phx-value-id={link["id"]}
                        aria-label={"Remove link #{link["title"]}"}
                      >Remove link</button>
                    </form>
                  </li>
                </ul>
                <p :if={@link_error} role="alert" class="alert alert-error">{@link_error}</p>
                <section class="space-y-2">
                  <h2 class="text-lg font-semibold">Link another work</h2>
                  <div :if={@link_chosen} class="space-y-2">
                    <p>Link {@link_chosen["title"]} with {@book["title"]}.</p>
                    <form id="link-form" phx-submit="link" class="flex gap-2">
                      <input
                        type="text"
                        name="note"
                        aria-label="Link note"
                        maxlength="200"
                        placeholder="Note (optional)"
                        class="input input-bordered input-sm flex-1"
                      />
                      <button type="submit" class="btn btn-sm btn-primary" aria-label="Link">Link</button>
                      <button
                        type="button"
                        class="btn btn-sm"
                        phx-click="link_cancel"
                        aria-label="Cancel link"
                      >Cancel</button>
                    </form>
                  </div>
                  <div :if={!@link_chosen}>
                    <form id="link-search" phx-change="link_query" phx-submit="link_query">
                      <input
                        type="search"
                        name="query"
                        aria-label="Find a work to link"
                        placeholder="Find a work to link"
                        phx-debounce="200"
                        autocomplete="off"
                        class="input input-bordered input-sm w-full max-w-md"
                      />
                    </form>
                    <p :if={@link_found == []} class="opacity-70">No other work found.</p>
                    <ul
                      :if={@link_found not in [nil, []]}
                      aria-label="Works to link"
                      class="mt-2 space-y-1"
                    >
                      <li :for={item <- @link_found}>
                        <a href={"/works/#{item["id"]}"} aria-label={item["title"]} class="link">{item[
                          "title"
                        ]}</a>
                        <span class="opacity-70">{Format.author_line(item["authors"])}{if item[
                                                                                            "year"
                                                                                          ],
                                                                                          do:
                                                                                            " (#{item["year"]})"}</span>
                        <button
                          type="button"
                          class="btn btn-xs"
                          phx-click="link_choose"
                          phx-value-id={item["id"]}
                          aria-label={"Choose #{item["title"]}"}
                        >Choose</button>
                      </li>
                    </ul>
                  </div>
                </section>

                <section class="space-y-2">
                  <h2 class="text-lg font-semibold">Web links</h2>
                  <p :if={@web_links == []} class="opacity-70">
                    No web links yet. Keep the page of the publisher, the online version or an article the work refers to.
                  </p>
                  <ul :if={@web_links != []} aria-label="Web links" class="space-y-3">
                    <li :for={{link, index} <- Enum.with_index(@web_links)}>
                      <div>
                        <a
                          href={link["url"]}
                          target="_blank"
                          rel="noopener noreferrer"
                          aria-label={link["url"]}
                          class="link break-all"
                        >{link["url"]}</a>
                      </div>
                      <form
                        id={"web-note-#{index}"}
                        phx-submit="web_note_save"
                        class="mt-1 flex gap-2"
                      >
                        <input type="hidden" name="url" value={link["url"]} />
                        <input
                          type="text"
                          name="note"
                          value={link["note"]}
                          aria-label="Web link note"
                          maxlength="200"
                          placeholder="What is on this page?"
                          class="input input-bordered input-sm flex-1"
                        />
                        <button
                          type="submit"
                          class="btn btn-sm"
                          aria-label={"Save note #{link["url"]}"}
                        >Save note</button>
                        <button
                          type="button"
                          class="btn btn-sm"
                          phx-click="web_unlink"
                          phx-value-url={link["url"]}
                          aria-label={"Remove web link #{link["url"]}"}
                        >Remove</button>
                      </form>
                    </li>
                  </ul>
                  <p :if={@web_link_error} role="alert" class="alert alert-error">
                    {@web_link_error}
                  </p>
                  <form id="web-link-form" phx-submit="web_link_add" class="flex flex-wrap gap-2">
                    <input
                      type="url"
                      name="url"
                      required
                      aria-label="Web address"
                      placeholder="https://"
                      class="input input-bordered input-sm flex-1 min-w-64"
                    />
                    <input
                      type="text"
                      name="note"
                      aria-label="Web link note"
                      maxlength="200"
                      placeholder="Note (optional)"
                      class="input input-bordered input-sm flex-1"
                    />
                    <button type="submit" class="btn btn-sm btn-primary" aria-label="Add web link">
                      Add web link
                    </button>
                  </form>
                </section>
              </div>

              <div :if={@active == "manage"} class="space-y-6">
                <section class="space-y-1">
                  <h2 class="text-lg font-semibold">Export</h2>
                  <div :if={@book["citeKey"]}>
                    <p>
                      <a
                        href={"/works/#{@book["id"]}/export.md"}
                        class="link"
                        aria-label="Export Markdown"
                      >Export Markdown</a>
                      <span class="opacity-70">metadata, highlights and notes in one file</span>
                    </p>
                    <p>
                      Cite as <a
                        href={"/works/#{@book["id"]}/citation/bibtex"}
                        class="link"
                        aria-label="BibTeX"
                      >BibTeX</a>, <a
                        href={"/works/#{@book["id"]}/citation/ris"}
                        class="link"
                        aria-label="RIS"
                      >RIS</a>,
                      <a
                        href={"/works/#{@book["id"]}/citation/csl-json"}
                        class="link"
                        aria-label="CSL-JSON"
                      >CSL-JSON</a>
                    </p>
                  </div>
                  <p :if={!@book["citeKey"]} class="opacity-70">
                    Set a cite key to export the metadata, highlights and notes as a Markdown file, or to cite the work.
                  </p>
                </section>

                <section class="space-y-2">
                  <h2 class="text-lg font-semibold">Merge another work</h2>
                  <p :if={@merge_done} role="status" class="alert">{@merge_done}</p>
                  <form id="merge-search" phx-change="merge_query" phx-submit="merge_query">
                    <input
                      type="search"
                      name="query"
                      aria-label="Find a work to merge in"
                      placeholder="Find a work to merge in"
                      phx-debounce="200"
                      autocomplete="off"
                      class="input input-bordered input-sm w-full max-w-md"
                    />
                  </form>
                  <p :if={@merge_found == []} class="opacity-70">No other work found.</p>
                  <ul
                    :if={@merge_found not in [nil, []]}
                    aria-label="Works to merge in"
                    class="space-y-2"
                  >
                    <li :for={item <- @merge_found}>
                      <a href={"/works/#{item["id"]}"} aria-label={item["title"]} class="link">{item[
                        "title"
                      ]}</a>
                      <span class="opacity-70">{Format.author_line(item["authors"])}{if item["year"],
                        do: " (#{item["year"]})"}</span>
                      <div
                        :if={@merge_candidate && @merge_candidate["id"] == item["id"]}
                        class="mt-1 space-y-1"
                      >
                        <p>
                          Merge {item["title"]} into {@book["title"]}? Its files move here and its folder goes. A merge cannot be undone with shelf undo.
                        </p>
                        <button
                          type="button"
                          class="btn btn-sm btn-error"
                          phx-click="merge_confirm"
                          aria-label="Confirm merge"
                        >Confirm</button>
                        <button
                          type="button"
                          class="btn btn-sm"
                          phx-click="merge_cancel"
                          aria-label="Cancel merge"
                        >Cancel</button>
                      </div>
                      <button
                        :if={!(@merge_candidate && @merge_candidate["id"] == item["id"])}
                        type="button"
                        class="btn btn-xs"
                        phx-click="merge_pick"
                        phx-value-id={item["id"]}
                        aria-label="Merge into this book"
                      >Merge into this book</button>
                    </li>
                  </ul>
                </section>

                <section class="danger-zone space-y-2">
                  <h2 class="text-lg font-semibold">Delete</h2>
                  <div :if={@deleting} class="space-y-2">
                    <p>
                      Move {@book["title"]} and its {if length(@book["files"]) == 1,
                        do: "file",
                        else: "#{length(@book["files"])} files"} to the trash? shelf undo brings it back; shelf trash empty deletes for good.
                    </p>
                    <button
                      type="button"
                      class="btn btn-sm btn-error"
                      phx-click="delete_confirm"
                      aria-label="Confirm delete"
                    >Confirm</button>
                    <button
                      type="button"
                      class="btn btn-sm"
                      phx-click="delete_cancel"
                      aria-label="Cancel delete"
                    >Cancel</button>
                  </div>
                  <button
                    :if={!@deleting}
                    type="button"
                    class="btn btn-sm btn-error btn-outline"
                    phx-click="delete_ask"
                    aria-label="Delete this work"
                  >Delete this work</button>
                </section>
              </div>
            </div>
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end

  attr :label, :string, required: true
  slot :inner_block, required: true

  defp fact(assigns) do
    ~H"""
    <dt class="opacity-70">{@label}</dt>
    <dd>{render_slot(@inner_block)}</dd>
    """
  end
end
