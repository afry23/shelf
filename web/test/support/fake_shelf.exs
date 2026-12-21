#!/usr/bin/env elixir
# A stand-in for `shelf rpc` in the tests of the web app. It speaks the same NDJSON protocol and answers from a
# fixtures file (env FAKE_SHELF_FIXTURES) that is read again for every request, so a step can change an answer
# while the process runs.
#
# A fixture is looked up under "method:id:name", "method:id" and "method". Its keys:
#   result      the answer (any JSON)
#   error       {"kind": ..., "message": ...}
#   echo        true: answer with the parameters
#   delay_ms    wait before the answer
#   crash       true: end the process without an answer
#   big         n: answer {"text": <n characters>}
#   cases       [{"when": {param: value}, "result": ...}]: the first case whose params all match answers
#   works       (key "works": {id: work}) works.get, works.patch, works.setTags, readingList.add/remove over these
#   lists       (key "lists": [{id, name, works}]) lists.* over these and the works (kept in memory)
#   annotations [annotation, ...] annotations.list/add/update/delete over these (kept in memory)
#   dataset     [work, ...]: works.browse over these works (q filters, sort, order, offset, limit, facets)
# `status` has a default (protocol 1).
#
# Started with another first argument than `rpc` it is a long run (`reindex`, `scan`, ...). The fixture "jobs" maps the
# arguments before `--json` (e.g. "reindex --metadata-only") to:
#   progress     [[phase, done, total], ...]  written to stderr as {"phase","done","total"}
#   log          [text, ...]                  plain lines on stderr
#   result       the object written to stdout
#   delay_ms     wait after every line
#   exit         the exit code (default 0)
#   hang         true: wait for a signal after the lines
#   ignore_term  true: SIGTERM does not stop it (only SIGKILL does)
#   echo_args    true: the arguments are written as a plain line first

defmodule Notes do
  @methods ~w(annotations.list annotations.add annotations.update annotations.delete)

  def handles?(method, fixtures), do: method in @methods and is_list(fixtures["annotations"])

  defp store(fixtures) do
    case Process.get(:annotations) do
      nil ->
        Process.put(:annotations, fixtures["annotations"])
        fixtures["annotations"]

      list ->
        list
    end
  end

  def call(id, "annotations.list", params, fixtures) do
    list = store(fixtures)

    items =
      case params do
        %{"file" => file} -> Enum.filter(list, &(&1["file"] == file))
        %{"work" => work} -> Enum.filter(list, &String.starts_with?(&1["file"], work <> "~"))
      end

    %{"id" => id, "result" => items}
  end

  def call(id, "annotations.add", %{"color" => color}, _fixtures)
      when color not in [nil, "yellow", "green", "blue", "pink", "orange"],
      do: %{
        "id" => id,
        "error" => %{"kind" => "Invalid", "message" => "color '#{color}' is not a color"}
      }

  def call(id, "annotations.add", %{"file" => file} = params, fixtures) do
    list = store(fixtures)
    quote_ = params["quote"]
    key = {params["kind"], params["locator"], quote_ && quote_["exact"]}

    case Enum.find(
           list,
           &(&1["file"] == file and
               {&1["kind"], &1["locator"], &1["quote"] && &1["quote"]["exact"]} == key)
         ) do
      nil ->
        new = %{
          "id" => "A#{length(list) + 1}",
          "file" => file,
          "kind" => params["kind"],
          "locator" => params["locator"],
          "quote" => quote_ && Map.merge(%{"prefix" => nil, "suffix" => nil}, quote_),
          "color" => params["color"],
          "note" => params["note"],
          "rects" => params["rects"],
          "createdAt" => "2026-01-01T00:00:00Z",
          "updatedAt" => "2026-01-01T00:00:00Z"
        }

        Process.put(:annotations, list ++ [new])
        %{"id" => id, "result" => Map.put(new, "created", true)}

      old ->
        %{"id" => id, "result" => Map.put(old, "created", false)}
    end
  end

  def call(
        id,
        "annotations.update",
        %{"file" => file, "annotation" => aid, "patch" => patch},
        fixtures
      ) do
    list = store(fixtures)

    case Enum.find(list, &(&1["id"] == aid and &1["file"] == file)) do
      nil ->
        %{"id" => id, "error" => %{"kind" => "NotFound", "message" => "no annotation #{aid}"}}

      old ->
        new = Map.merge(old, Map.take(patch, ~w(note color)))
        Process.put(:annotations, Enum.map(list, &if(&1["id"] == aid, do: new, else: &1)))
        %{"id" => id, "result" => new}
    end
  end

  def call(id, "annotations.delete", %{"file" => file, "annotation" => aid}, fixtures) do
    list = store(fixtures)
    Process.put(:annotations, Enum.reject(list, &(&1["id"] == aid and &1["file"] == file)))
    %{"id" => id, "result" => %{}}
  end
end

defmodule Lists do
  def handles?("lists." <> _ = method, fixtures),
    do:
      not Map.has_key?(fixtures, method) and
        (is_map(fixtures["works"]) or is_list(fixtures["lists"]))

  def handles?(_, _), do: false

  defp store(fixtures), do: Process.get(:lists) || fixtures["lists"] || []

  defp works(fixtures) do
    Process.get(:works) || fixtures["works"] ||
      Map.new(get_in(fixtures, ["works.browse", "dataset"]) || [], &{&1["id"], &1})
  end

  def of(work, fixtures) do
    for list <- store(fixtures), work in list["works"], do: Map.take(list, ~w(id name))
  end

  def call(id, "lists.list", _, fixtures) do
    lists = Enum.map(store(fixtures), &summary(&1, fixtures))
    ok(id, %{"total" => length(lists), "lists" => lists})
  end

  def call(id, "lists.create", %{"name" => name}, fixtures) do
    lists = store(fixtures)

    if taken?(lists, name, nil) do
      conflict(id, name)
    else
      list = %{"id" => "L#{length(lists) + 1}", "name" => name, "works" => []}
      Process.put(:lists, lists ++ [list])
      ok(id, summary(list, fixtures))
    end
  end

  def call(id, method, %{"list" => reference} = params, fixtures) do
    lists = store(fixtures)
    wanted = String.downcase(reference)

    case Enum.find(lists, &(&1["id"] == reference or String.downcase(&1["name"]) == wanted)) do
      nil ->
        %{
          "id" => id,
          "error" => %{"kind" => "NotFound", "message" => "no reading list '#{reference}'"}
        }

      list ->
        run(id, method, list, params, lists, fixtures)
    end
  end

  defp run(id, "lists.get", list, _, _, fixtures), do: ok(id, detail(list, fixtures))

  defp run(id, "lists.rename", list, %{"name" => name}, lists, fixtures) do
    if taken?(lists, name, list["id"]),
      do: conflict(id, name),
      else: ok(id, summary(save(lists, %{list | "name" => name}), fixtures))
  end

  defp run(id, "lists.delete", list, _, lists, fixtures) do
    Process.put(:lists, Enum.reject(lists, &(&1["id"] == list["id"])))
    ok(id, summary(list, fixtures))
  end

  defp run(id, "lists.add", list, %{"ids" => ids}, lists, fixtures),
    do: changed(id, list, ids -- list["works"], &(&1 ++ &2), lists, fixtures)

  defp run(id, "lists.remove", list, %{"ids" => ids}, lists, fixtures) do
    found = Enum.filter(ids, &(&1 in list["works"]))
    changed(id, list, found, &(&1 -- &2), lists, fixtures)
  end

  defp run(id, "lists.move", list, %{"id" => work, "position" => position}, lists, fixtures) do
    order = List.insert_at(List.delete(list["works"], work), position - 1, work)
    ok(id, detail(save(lists, %{list | "works" => order}), fixtures))
  end

  defp changed(id, list, ids, change, lists, fixtures) do
    new = save(lists, %{list | "works" => change.(list["works"], ids)})
    ok(id, Map.put(summary(new, fixtures), "changed", length(ids)))
  end

  defp save(lists, list) do
    Process.put(:lists, Enum.map(lists, &if(&1["id"] == list["id"], do: list, else: &1)))
    list
  end

  defp taken?(lists, name, except),
    do:
      Enum.any?(
        lists,
        &(&1["id"] != except and String.downcase(&1["name"]) == String.downcase(name))
      )

  defp shown(list, fixtures) do
    works = works(fixtures)
    for id <- list["works"], work = works[id], do: work
  end

  defp summary(list, fixtures) do
    shown = shown(list, fixtures)

    %{
      "id" => list["id"],
      "name" => list["name"],
      "total" => length(shown),
      "read" => Enum.count(shown, &(&1["readStatus"] == "read"))
    }
  end

  defp detail(list, fixtures),
    do: Map.put(summary(list, fixtures), "works", shown(list, fixtures))

  defp conflict(id, name),
    do: %{
      "id" => id,
      "error" => %{"kind" => "Conflict", "message" => "there is a reading list '#{name}' already"}
    }

  defp ok(id, result), do: %{"id" => id, "result" => result}
end

defmodule Reviews do
  # reviews.get / reviews.save over the fixture "reviews" (work ID => Markdown text), written back to the fixtures file
  # so that a step can see what was saved. An empty text removes the review.
  @methods ~w(reviews.get reviews.save)

  def handles?(method, fixtures),
    do: method in @methods and is_map(fixtures["reviews"]) and not is_map_key(fixtures, method)

  def call(id, "reviews.get", %{"id" => work}, fixtures),
    do: %{
      "id" => id,
      "result" => %{"content" => fixtures["reviews"][work] || "", "updatedAt" => nil}
    }

  def call(id, "reviews.save", %{"id" => work, "content" => content}, fixtures) do
    reviews =
      if String.trim(content) == "",
        do: Map.delete(fixtures["reviews"], work),
        else: Map.put(fixtures["reviews"], work, content)

    path = System.fetch_env!("FAKE_SHELF_FIXTURES")
    File.write!(path, JSON.encode!(Map.put(fixtures, "reviews", reviews)))
    %{"id" => id, "result" => %{"content" => content, "updatedAt" => nil}}
  end
end

defmodule Works do
  @methods ~w(works.create works.get works.patch works.setTags readingList.list readingList.add readingList.remove works.links works.link works.unlink works.merge works.delete works.addFile works.convert files.delete files.move files.split)

  def handles?(method, fixtures), do: method in @methods and is_map(fixtures["works"])

  defp store(fixtures) do
    case Process.get(:works) do
      nil ->
        Process.put(:works, fixtures["works"])
        fixtures["works"]

      works ->
        works
    end
  end

  # A work that is only online has an address instead of a file (F-GRP-11).
  def call(id, "works.create", %{"url" => url} = params, fixtures) do
    works = store(fixtures)

    cond do
      Map.has_key?(params, "path") ->
        error(id, "Invalid", "give a path or a url, not both")

      not String.starts_with?(url, ["http://", "https://"]) ->
        error(id, "Invalid", "#{url} is not a web address (http or https)")

      is_nil(params["title"]) ->
        error(id, "Invalid", "a work without a file needs a title")

      true ->
        wid = "NEW-" <> Path.basename(URI.parse(url).path || "online")

        new = %{
          "id" => wid,
          "title" => params["title"],
          "authors" => params["authors"] || ["Unknown Author"],
          "year" => params["year"],
          "kind" => params["kind"],
          "tags" => [],
          "readStatus" => "unread",
          "hasCover" => false,
          "toc" => [],
          "files" => [],
          "readFile" => nil,
          "sourceUrl" => url
        }

        Process.put(:works, Map.put(works, wid, new))
        ok(id, %{"work" => wid, "url" => url, "folder" => "Books/" <> wid})
    end
  end

  def call(id, "works.create", %{"path" => path} = params, fixtures) do
    works = store(fixtures)

    year = params["year"]

    cond do
      not File.exists?(path) ->
        error(id, "Invalid", "the file #{path} does not exist")

      year != nil and not is_integer(year) ->
        error(id, "Invalid", "year '#{year}' is not a number")

      true ->
        create_work(id, path, params, works)
    end
  end

  def call(id, "readingList.list", _params, fixtures) do
    items =
      store(fixtures)
      |> Map.values()
      |> Enum.filter(&(&1["readingListAt"] && &1["readStatus"] != "read"))
      |> Enum.sort_by(&{&1["readingListAt"], &1["title"]})

    ok(id, %{"total" => length(items), "works" => items})
  end

  def call(id, "files." <> _ = method, params, fixtures),
    do: file_call(id, method, params, store(fixtures))

  def call(id, method, params, fixtures) do
    works = store(fixtures)
    wid = params["id"]

    case works[wid] do
      nil ->
        %{"id" => id, "error" => %{"kind" => "NotFound", "message" => "no work matches '#{wid}'"}}

      work ->
        run(id, method, work, params, works)
    end
  end

  defp create_work(id, path, params, works) do
    name = Path.basename(path)
    wid = "NEW-" <> name

    new = %{
      "id" => wid,
      "title" => params["title"] || name,
      "authors" => params["authors"] || [],
      "year" => params["year"],
      "kind" => params["kind"],
      "tags" => [],
      "readStatus" => "unread",
      "hasCover" => false,
      "toc" => [],
      "files" => [
        %{
          "id" => wid <> "~" <> name,
          "name" => name,
          "format" => String.trim_leading(Path.extname(name), "."),
          "sizeBytes" => File.stat!(path).size,
          "pages" => nil,
          "progress" => nil,
          "role" => "book"
        }
      ],
      "readFile" => wid <> "~" <> name
    }

    Process.put(:works, Map.put(works, wid, new))
    ok(id, %{"work" => wid, "file" => name, "folder" => "Books/" <> name})
  end

  # -- files (the ID of a file is "<work>~<name>")

  defp file_call(id, method, params, works) do
    fid = params["id"]

    found =
      Enum.find_value(works, fn {_, w} ->
        case Enum.find(w["files"], &(&1["id"] == fid)) do
          nil -> nil
          f -> {w, f}
        end
      end)

    case found do
      nil -> error(id, "NotFound", "no file matches '#{fid}'")
      {work, file} -> file_run(id, method, work, file, params, works)
    end
  end

  defp take_file(works, work, file) do
    rest = Enum.reject(work["files"], &(&1["id"] == file["id"]))

    if rest == [],
      do: {Map.delete(works, work["id"]), true},
      else: {Map.put(works, work["id"], Map.put(work, "files", rest)), false}
  end

  defp file_run(id, "files.delete", work, file, _, works) do
    {works, gone} = take_file(works, work, file)
    Process.put(:works, works)

    ok(id, %{
      "work" => work["id"],
      "trashed" => 1,
      "files" => [file["name"]],
      "workRemoved" => gone
    })
  end

  defp file_run(id, "files.split", work, file, _, works),
    do: file_run(id, "files.move", work, file, %{"new" => true}, works)

  defp file_run(id, "files.move", work, file, params, works) do
    {works, gone} = take_file(works, work, file)

    {target, works} =
      case params do
        %{"new" => true} ->
          nid = "NEW-" <> file["name"]

          new = %{
            "id" => nid,
            "title" => file["name"],
            "authors" => [],
            "tags" => [],
            "readStatus" => "unread",
            "hasCover" => false,
            "toc" => [],
            "files" => [Map.put(file, "id", nid <> "~" <> file["name"])],
            "readFile" => nid <> "~" <> file["name"]
          }

          {nid, Map.put(works, nid, new)}

        %{"to" => to} ->
          t = works[to]
          moved = Map.put(file, "id", to <> "~" <> file["name"])
          {to, Map.put(works, to, Map.put(t, "files", t["files"] ++ [moved]))}
      end

    Process.put(:works, works)

    ok(id, %{
      "work" => work["id"],
      "target" => target,
      "file" => file["name"],
      "workRemoved" => gone
    })
  end

  defp links_of(work, works) do
    links = Process.get(:links, %{})

    items =
      for {{a, b}, note} <- links, a == work["id"], works[b] do
        o = works[b]

        %{
          "id" => b,
          "title" => o["title"],
          "authors" => o["authors"],
          "year" => o["year"],
          "kind" => "related",
          "note" => note
        }
      end

    %{
      "id" => work["id"],
      "title" => work["title"],
      "total" => length(items),
      "links" => Enum.sort_by(items, & &1["title"]),
      "webLinks" => Map.get(Process.get(:web_links, %{}), work["id"], [])
    }
  end

  # The web links of a work, in the order they were added (F-LNK-10).
  defp put_web_links(work, fun) do
    all = Process.get(:web_links, %{})
    Process.put(:web_links, Map.put(all, work["id"], fun.(Map.get(all, work["id"], []))))
  end

  defp save(works, work), do: Process.put(:works, Map.put(works, work["id"], work))

  defp run(id, "works.get", work, _, _), do: ok(id, work)

  defp run(id, "works.links", work, _, works), do: ok(id, links_of(work, works))

  defp run(id, "works.link", work, %{"url" => url} = params, works) do
    if String.starts_with?(url, ["http://", "https://"]) do
      note = if params["note"] in [nil, ""], do: nil, else: params["note"]

      put_web_links(work, fn list ->
        if Enum.any?(list, &(&1["url"] == url)),
          do:
            Enum.map(list, fn link ->
              if link["url"] == url and Map.has_key?(params, "note"),
                do: %{link | "note" => note},
                else: link
            end),
          else: list ++ [%{"url" => url, "note" => note}]
      end)

      ok(id, links_of(work, works))
    else
      error(id, "Invalid", "#{url} is not a web address (http or https)")
    end
  end

  defp run(id, "works.unlink", work, %{"url" => url}, works) do
    put_web_links(work, fn list -> Enum.reject(list, &(&1["url"] == url)) end)
    ok(id, links_of(work, works))
  end

  defp run(id, "works.link", work, %{"other" => other} = params, works) do
    if works[other] do
      links = Process.get(:links, %{})
      links = Map.put(links, {work["id"], other}, params["note"] || links[{work["id"], other}])

      links =
        Map.put(links, {other, work["id"]}, params["otherNote"] || links[{other, work["id"]}])

      Process.put(:links, links)
      ok(id, links_of(work, works))
    else
      error(id, "NotFound", "no work matches '#{other}'")
    end
  end

  defp run(id, "works.unlink", work, %{"other" => other}, works) do
    Process.put(
      :links,
      Process.get(:links, %{})
      |> Map.delete({work["id"], other})
      |> Map.delete({other, work["id"]})
    )

    ok(id, links_of(work, works))
  end

  defp run(id, "works.merge", work, %{"from" => from}, works) do
    cond do
      from == work["id"] ->
        error(id, "Invalid", "a work cannot be merged into itself")

      works[from] == nil ->
        error(id, "NotFound", "no work matches '#{from}'")

      true ->
        moved = works[from]["files"]

        Process.put(
          :works,
          works
          |> Map.delete(from)
          |> Map.put(work["id"], Map.update!(work, "files", &(&1 ++ moved)))
        )

        ok(id, %{
          "id" => work["id"],
          "merged" => from,
          "movedFiles" => length(moved),
          "leftoverFolder" => nil
        })
    end
  end

  defp run(id, "works.addFile", work, %{"path" => path} = params, works) do
    if File.exists?(path) do
      name = Path.basename(path)
      role = if params["role"] == "notes", do: "notes", else: "book"

      new = %{
        "id" => work["id"] <> "~" <> name,
        "name" => name,
        "format" => String.trim_leading(Path.extname(name), "."),
        "sizeBytes" => File.stat!(path).size,
        "pages" => nil,
        "progress" => nil,
        "role" => role
      }

      replaced = Enum.find(work["files"], &(&1["id"] == params["replace"]))
      files = Enum.reject(work["files"], &(&1["id"] == params["replace"])) ++ [new]
      Process.put(:added, [{path, params} | Process.get(:added, [])])
      update_quiet(works, Map.put(work, "files", files))
      ok(id, %{"work" => work["id"], "file" => name, "replaced" => replaced && replaced["name"]})
    else
      error(id, "Invalid", "the file #{path} does not exist")
    end
  end

  defp run(id, "works.convert", work, params, works) do
    pdfs = Enum.filter(work["files"], &(&1["format"] == "pdf" and &1["role"] == "book"))
    source = Enum.find(pdfs, &(&1["id"] == params["file"])) || List.first(pdfs)
    old = Enum.find(work["files"], &(&1["format"] == "epub" and &1["role"] == "book"))

    cond do
      source == nil ->
        error(id, "Invalid", "the work has no PDF to convert")

      old && params["replace"] != true ->
        error(id, "Conflict", "the work has an EPUB already: replace it")

      true ->
        name = Path.rootname(source["name"]) <> ".epub"

        new = %{
          "id" => work["id"] <> "~" <> name,
          "name" => name,
          "format" => "epub",
          "sizeBytes" => 1000,
          "pages" => nil,
          "progress" => nil,
          "role" => "book"
        }

        files = Enum.reject(work["files"], &(old && &1["id"] == old["id"])) ++ [new]
        update_quiet(works, Map.put(work, "files", files))

        ok(id, %{
          "work" => work["id"],
          "source" => source["name"],
          "file" => name,
          "replaced" => old && old["name"]
        })
    end
  end

  defp run(id, "works.delete", work, _, works) do
    Process.put(:works, Map.delete(works, work["id"]))
    names = Enum.map(work["files"], & &1["name"])

    ok(id, %{
      "work" => work["id"],
      "trashed" => length(names),
      "files" => names,
      "workRemoved" => true
    })
  end

  defp run(id, "readingList.add", %{"readStatus" => "read"}, _, _),
    do: error(id, "Conflict", "already read: set it to unread first")

  defp run(id, "readingList.add", work, _, works),
    do: update(id, works, Map.put(work, "readingListAt", "2026-01-01T00:00:00Z"))

  defp run(id, "readingList.remove", work, _, works),
    do: update(id, works, Map.put(work, "readingListAt", nil))

  defp run(id, "works.setTags", work, %{"tags" => tags}, works) do
    case Enum.find(tags, &String.contains?(&1, "//")) do
      nil ->
        new = tags |> Enum.uniq() |> Enum.sort()
        save(works, Map.put(work, "tags", new))

        ok(id, %{
          "id" => work["id"],
          "tags" => new,
          "added" => new -- work["tags"],
          "removed" => work["tags"] -- new
        })

      bad ->
        error(id, "Invalid", "tag '#{bad}' is not valid")
    end
  end

  defp run(id, "works.patch", work, %{"patch" => patch}, works) do
    Enum.reduce_while(patch, {:ok, work}, fn {key, value}, {:ok, w} ->
      case apply_field(key, value) do
        {:ok, field, v} -> {:cont, {:ok, Map.put(w, field, v)}}
        {:error, message} -> {:halt, {:error, message}}
      end
    end)
    |> case do
      {:ok, %{"readStatus" => "read"} = new} ->
        update(id, works, Map.put(new, "readingListAt", nil))

      {:ok, new} ->
        update(id, works, new)

      {:error, message} ->
        error(id, "Invalid", message)
    end
  end

  defp apply_field("year", v) when is_integer(v) or is_nil(v), do: {:ok, "year", v}
  defp apply_field("year", v), do: {:error, "year '#{v}' is not a number"}
  defp apply_field("seriesIndex", v) when is_number(v) or is_nil(v), do: {:ok, "seriesIndex", v}
  defp apply_field("seriesIndex", v), do: {:error, "seriesIndex '#{v}' is not a number"}
  defp apply_field("isbn", v), do: {:ok, "isbn13", v}
  defp apply_field("citeKey", nil), do: {:ok, "citeKey", nil}

  defp apply_field("citeKey", v) do
    if v =~ ~r/^[A-Za-z0-9:_\-.]+$/,
      do: {:ok, "citeKey", v},
      else: {:error, "cite key '#{v}' cannot be used by BibTeX"}
  end

  defp apply_field(key, v), do: {:ok, key, v}

  defp update_quiet(works, work), do: save(works, work)

  defp update(id, works, work) do
    save(works, work)
    ok(id, work)
  end

  defp ok(id, result), do: %{"id" => id, "result" => result}

  defp error(id, kind, message),
    do: %{"id" => id, "error" => %{"kind" => kind, "message" => message}}
end

defmodule Dataset do
  @facets [
    {"tags", "tag"},
    {"authors", "author"},
    {"publishers", "publisher"},
    {"languages", "lang"},
    {"years", "year"},
    {"formats", "format"},
    {"statuses", "status"},
    {"series", "series"},
    {"types", "type"}
  ]

  def browse(id, works, params) do
    q = params["q"] || ""

    case filter(works, tokens(q)) do
      {:error, message} ->
        %{"id" => id, "error" => %{"kind" => "Invalid", "message" => message}}

      {:ok, found} ->
        sorted = sort(found, params["sort"] || "title", params["order"] || "asc")
        offset = to_int(params["offset"], 0)
        limit = to_int(params["limit"], 20)

        %{
          "id" => id,
          "result" => %{
            "total" => length(found),
            "offset" => offset,
            "limit" => limit,
            "items" => sorted |> Enum.drop(offset) |> Enum.take(limit),
            "facets" => facets(found)
          }
        }
    end
  end

  # tags.list over the same works, for the tag tree beside the library.
  def tags(works) do
    tagged = Enum.map(works, &(&1["tags"] || []))
    paths = tagged |> Enum.concat() |> Enum.uniq()

    %{
      "result" => %{
        "tags" => length(paths),
        "untagged" => Enum.count(tagged, &(&1 == [])),
        "roots" => folders(paths, tagged, [])
      }
    }
  end

  defp folders(paths, tagged, above) do
    depth = length(above)

    paths
    |> Enum.map(&String.split(&1, "/"))
    |> Enum.filter(&(Enum.take(&1, depth) == above and length(&1) > depth))
    |> Enum.map(&Enum.at(&1, depth))
    |> Enum.uniq()
    |> Enum.sort()
    |> Enum.map(fn name ->
      path = Enum.join(above ++ [name], "/")

      %{
        "name" => name,
        "path" => path,
        "works" => Enum.count(tagged, fn tags -> Enum.any?(tags, &below?(&1, path)) end),
        "direct" => Enum.count(tagged, &(path in &1)),
        "children" => folders(paths, tagged, above ++ [name])
      }
    end)
  end

  defp below?(tag, path), do: tag == path or String.starts_with?(tag, path <> "/")

  defp to_int(nil, d), do: d
  defp to_int(n, _) when is_integer(n), do: n

  defp to_int(s, d),
    do:
      (case Integer.parse(s) do
         {n, ""} -> n
         _ -> d
       end)

  defp tokens(q), do: Regex.scan(~r/(?:[^\s"]|"[^"]*")+/, q) |> List.flatten()

  defp filter(works, []), do: {:ok, works}

  defp filter(works, ["-has:tags" | rest]),
    do: filter(Enum.filter(works, &(&1["tags"] in [nil, []])), rest)

  defp filter(works, [token | rest]) do
    case Regex.run(
           ~r/^(tag|author|publisher|lang|year|format|status|series|type|title):"?(.*?)"?$/,
           token
         ) do
      [_, "title", v] ->
        filter(
          Enum.filter(works, &String.contains?(String.downcase(&1["title"]), String.downcase(v))),
          rest
        )

      [_, "year", v] ->
        case Integer.parse(v) do
          {n, ""} -> filter(Enum.filter(works, &(&1["year"] == n)), rest)
          _ -> {:error, "year: '#{v}' is not a number"}
        end

      [_, "tag", v] ->
        filter(Enum.filter(works, fn w -> Enum.any?(values(w, "tag"), &below?(&1, v)) end), rest)

      [_, field, v] ->
        filter(Enum.filter(works, &(v in values(&1, field))), rest)

      _ ->
        {:error, "unknown filter #{token}"}
    end
  end

  defp values(w, "tag"), do: w["tags"] || []
  defp values(w, "author"), do: w["authors"] || []
  defp values(w, "publisher"), do: List.wrap(w["publisher"])
  defp values(w, "lang"), do: List.wrap(w["language"])
  defp values(w, "year"), do: List.wrap(w["year"]) |> Enum.map(&to_string/1)
  defp values(w, "format"), do: w["formats"] || []
  defp values(w, "status"), do: List.wrap(w["readStatus"])
  defp values(w, "series"), do: List.wrap(w["series"])
  defp values(w, "type"), do: List.wrap(w["type"])

  defp sort(works, field, order) do
    key = fn w ->
      case field do
        "year" -> w["year"] || 0
        "author" -> surname(List.first(w["authors"] || []) || "")
        _ -> String.downcase(w["title"])
      end
    end

    sorted = Enum.sort_by(works, key)
    if order == "desc", do: Enum.reverse(sorted), else: sorted
  end

  # The last word of the name, without accents: "Jördis Ålander" sorts as "alander".
  defp surname(name) do
    name
    |> String.split()
    |> List.last("")
    |> String.normalize(:nfd)
    |> String.downcase()
    |> String.replace(~r/[^a-z]/, "")
  end

  defp facets(works) do
    for {key, field} <- @facets, into: %{} do
      counts = works |> Enum.flat_map(&(values(&1, field) |> Enum.uniq())) |> Enum.frequencies()

      list =
        counts
        |> Enum.sort_by(fn {v, n} -> {-n, v} end)
        |> Enum.map(fn {v, n} -> %{"value" => v, "count" => n} end)

      {key, list}
    end
  end
end

defmodule Fake do
  def fixtures do
    with path when is_binary(path) <- System.get_env("FAKE_SHELF_FIXTURES"),
         {:ok, text} <- File.read(path),
         {:ok, map} <- JSON.decode(text) do
      map
    else
      _ -> %{}
    end
  end

  def lookup(fixtures, method, params) do
    id = params["id"]
    name = params["name"]

    [if(id && name, do: "#{method}:#{id}:#{name}"), if(id, do: "#{method}:#{id}"), method]
    |> Enum.reject(&is_nil/1)
    |> Enum.find_value(&Map.get(fixtures, &1))
  end

  def answer(id, %{"crash" => true}, _params), do: {:halt, id}

  def answer(id, %{"delay_ms" => ms} = spec, params) do
    Process.sleep(ms)
    answer(id, Map.delete(spec, "delay_ms"), params)
  end

  def answer(id, %{"cases" => cases}, params) do
    found =
      Enum.find(cases, fn c ->
        Enum.all?(c["when"], fn
          {k, v} when is_list(v) or is_map(v) -> params[k] == v
          {k, v} -> to_string(params[k]) == to_string(v)
        end)
      end)

    if found, do: answer(id, found, params), else: answer(id, nil, params)
  end

  def answer(id, %{"dataset" => works}, params), do: Dataset.browse(id, works, params)
  def answer(id, %{"error" => error}, _), do: %{"id" => id, "error" => error}
  def answer(id, %{"echo" => true}, params), do: %{"id" => id, "result" => params}

  def answer(id, %{"big" => n}, _),
    do: %{"id" => id, "result" => %{"text" => String.duplicate("a", n)}}

  def answer(id, %{"result" => result}, _), do: %{"id" => id, "result" => result}

  def answer(id, nil, _),
    do: %{"id" => id, "error" => %{"kind" => "NotFound", "message" => "no fixture"}}

  def loop do
    case IO.read(:stdio, :line) do
      :eof ->
        :ok

      {:error, _} ->
        :ok

      line ->
        line = String.trim(line)
        if line == "", do: loop(), else: handle(JSON.decode!(line))
    end
  end

  defp handle(%{"id" => id, "method" => method} = request) do
    params = request["params"] || %{}
    fixtures = fixtures()

    cond do
      Notes.handles?(method, fixtures) ->
        IO.puts(encode(Notes.call(id, method, params, fixtures)))
        loop()

      Reviews.handles?(method, fixtures) ->
        IO.puts(encode(Reviews.call(id, method, params, fixtures)))
        loop()

      true ->
        handle_works(id, method, params, fixtures)
    end
  end

  defp with_lists("works.get", %{"result" => work} = reply, fixtures),
    do: %{reply | "result" => Map.put(work, "lists", Lists.of(work["id"], fixtures))}

  defp with_lists(_, reply, _), do: reply

  defp handle_works(id, method, params, fixtures) do
    cond do
      Lists.handles?(method, fixtures) ->
        IO.puts(encode(Lists.call(id, method, params, fixtures)))
        loop()

      Works.handles?(method, fixtures) ->
        IO.puts(encode(with_lists(method, Works.call(id, method, params, fixtures), fixtures)))
        loop()

      true ->
        respond(id, method, params, fixtures)
    end
  end

  defp respond(id, method, params, fixtures) do
    spec =
      case lookup(fixtures, method, params) do
        nil when method == "tags.list" and is_map_key(fixtures, "works.browse") ->
          Dataset.tags(fixtures["works.browse"]["dataset"] || [])

        nil when method == "status" ->
          %{"result" => %{"protocol" => 1, "version" => "fake", "works" => 0, "files" => 0}}

        other ->
          other
      end

    case answer(id, spec, params) do
      {:halt, _} ->
        System.halt(3)

      reply ->
        IO.puts(encode(reply))
        loop()
    end
  end

  # shelf leaves out a field whose value is null (RpcJson: WhenWritingNull), so the fake does too: the app must not
  # count on a key that is there with nil.
  defp encode(reply), do: JSON.encode!(drop_nils(reply))

  defp drop_nils(map) when is_map(map),
    do: for({k, v} <- map, v != nil, into: %{}, do: {k, drop_nils(v)})

  defp drop_nils(list) when is_list(list), do: Enum.map(list, &drop_nils/1)
  defp drop_nils(other), do: other
end

defmodule Run do
  def main(argv) do
    fixtures = System.fetch_env!("FAKE_SHELF_FIXTURES") |> File.read!() |> JSON.decode!()
    # The copy of an upload has a path that changes: it is "<upload>" in the key.
    key =
      argv
      |> Enum.take_while(&(&1 != "--json"))
      |> Enum.map_join(" ", &if(&1 =~ "shelf_web_upload_", do: "<upload>", else: &1))

    spec = get_in(fixtures, ["jobs", key]) || %{}
    delay = spec["delay_ms"] || 0

    if spec["ignore_term"], do: :os.set_signal(:sigterm, :ignore)
    if spec["echo_args"], do: IO.puts(:stderr, "args: " <> Enum.join(argv, " "))

    for line <- spec["log"] || [] do
      IO.puts(:stderr, line)
      Process.sleep(delay)
    end

    for [phase, done, total] <- spec["progress"] || [] do
      IO.puts(:stderr, JSON.encode!(%{"phase" => phase, "done" => done, "total" => total}))
      Process.sleep(delay)
    end

    if spec["result"], do: IO.puts(JSON.encode!(spec["result"]))
    if spec["hang"], do: Process.sleep(:infinity)
    System.halt(spec["exit"] || 0)
  end
end

case System.argv() do
  ["rpc" | _] -> Fake.loop()
  argv -> Run.main(argv)
end
