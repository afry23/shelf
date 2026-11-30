defmodule ShelfWeb.ToolsFeatureTest do
  use Cabbage.Feature, file: "tools.feature", async: false

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import ShelfWeb.JobHelpers
  import ShelfWeb.ShelfFixtures
  import_steps(ShelfWeb.HttpSteps)
  import_steps(ShelfWeb.LiveSteps)
  import_steps(ShelfWeb.JobSteps)

  @endpoint ShelfWebWeb.Endpoint

  setup do
    {:ok, %{view: nil}}
  end

  defwhen ~r/^I start the job "(?<kind>[^"]+)"$/, %{kind: kind}, _state do
    {:ok, _id} = ShelfWeb.Jobs.start(String.to_atom(kind))
    :ok
  end

  defthen ~r/^the job "(?<label>[^"]+)" was started$/, %{label: label}, _state do
    assert Enum.any?(ShelfWeb.Jobs.list(), &(&1.label == label))
  end

  defthen ~r/^the job "(?<label>[^"]+)" was started with the arguments "(?<args>[^"]+)"$/,
          %{label: label, args: args},
          _state do
    job = Enum.find(ShelfWeb.Jobs.list(), &(&1.label == label))
    assert job, "no job #{label}"
    assert Enum.join(job.args, " ") == args
  end

  defwhen ~r/^I import "(?<path>[^"]*)" as a "(?<as>[^"]+)" and (?<move>move|keep) the files$/,
          %{path: path, as: as, move: move},
          %{view: view} do
    view
    |> form("#import-form", %{
      "path" => path,
      "as" => as,
      "move" => (move == "move" && "true") || "false"
    })
    |> render_submit()

    :ok
  end

  defwhen ~r/^I install the model from "(?<folder>[^"]+)"$/, %{folder: folder}, %{view: view} do
    view |> form("#model-form", %{"from" => folder}) |> render_change()
    view |> element(~s(button[aria-label="Start Model install"])) |> render_click()
    :ok
  end

  # -- trash, cite keys

  defgiven ~r/^shelf measures a trash of (?<files>\d+) files and (?<bytes>\d+) bytes$/,
           %{files: files, bytes: bytes},
           _state do
    job_spec("trash empty", %{
      "result" => %{
        "deleted" => false,
        "files" => String.to_integer(files),
        "bytes" => String.to_integer(bytes)
      }
    })

    :ok
  end

  defgiven ~r/^shelf empties a trash of (?<files>\d+) files and (?<bytes>\d+) bytes$/,
           %{files: files, bytes: bytes},
           _state do
    job_spec("trash empty --yes", %{
      "result" => %{
        "deleted" => true,
        "files" => String.to_integer(files),
        "bytes" => String.to_integer(bytes)
      }
    })

    :ok
  end

  defgiven ~r/^shelf generates (?<n>\d+) cite keys$/, %{n: n}, _state do
    n = String.to_integer(n)

    job_spec("citekeys", %{
      "result" => %{
        "generated" => n,
        "works" => for(i <- 1..n//1, do: %{"id" => "w#{i}", "citeKey" => "key#{i}"})
      }
    })

    :ok
  end

  # -- BibTeX

  defgiven ~r/^shelf matches 1 of 2 entries of a BibTeX file$/, _vars, _state do
    result = fn applied ->
      %{
        "applied" => applied,
        "entries" => 2,
        "matched" => 1,
        "written" => 1,
        "results" => [
          %{
            "key" => "kp2019",
            "id" => "01J9Z3K0000000000000000001",
            "title" => "Kubernetes Patterns",
            "match" => "title",
            "changes" => [%{"field" => "doi", "action" => "fill", "bib" => "10.1000/kp"}]
          },
          %{"key" => "x2020", "problem" => "no work matches the title"}
        ]
      }
    end

    job_spec("import-bib <upload>", %{"result" => result.(false)})
    job_spec("import-bib --apply <upload>", %{"result" => result.(true)})
    :ok
  end

  defgiven ~r/^shelf refuses the BibTeX file with "(?<text>[^"]+)"$/, %{text: text}, _state do
    job_spec("import-bib <upload>", %{"log" => ["error: " <> text], "exit" => 1})
    :ok
  end

  defwhen ~r/^I choose the BibTeX file "(?<name>[^"]+)" with the content "(?<content>[^"]*)"$/,
          %{name: name, content: content},
          %{view: view} do
    view
    |> file_input("#bib-form", :bib, [
      %{name: name, content: content, type: "application/octet-stream"}
    ])
    |> render_upload(name)

    :ok
  end

  defwhen ~r/^I preview the BibTeX file$/, _vars, %{view: view} do
    view |> form("#bib-form") |> render_submit()
    :ok
  end

  # -- notes

  defgiven ~r/^shelf exports the notes of (?<n>\d+) works? as "(?<name>[^"]+)" with the text "(?<text>[^"]*)"$/,
           %{n: n, name: name, text: text},
           _state do
    files =
      for i <- 1..String.to_integer(n)//1,
          do: %{"fileName" => "#{i}-#{name}", "content" => text}

    put_fixture("annotations.export", %{
      "result" => %{
        "format" => "markdown",
        "works" => length(files),
        "skipped" => [],
        "files" => files
      }
    })

    :ok
  end
end
