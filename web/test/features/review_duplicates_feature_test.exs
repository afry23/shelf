defmodule ShelfWeb.ReviewDuplicatesFeatureTest do
  use Cabbage.Feature, file: "review-duplicates.feature", async: false

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import ShelfWeb.ShelfFixtures
  import_steps(ShelfWeb.HttpSteps)
  import_steps(ShelfWeb.LiveSteps)

  @endpoint ShelfWebWeb.Endpoint

  @kp "01J9Z3K0000000000000000001"
  @es "01J9Z3K0000000000000000002"

  setup do
    {:ok, %{view: nil}}
  end

  defgiven ~r/^a review queue with a grouping, an extraction error and a weak metadata entry$/,
           _vars,
           _state do
    use_fixtures(tmp_dir("review"))
    start_pool([])

    put_fixture("review.list", %{
      "result" => %{
        "total" => 3,
        "entries" => [
          %{
            "id" => "r1",
            "kind" => "grouping",
            "createdAt" => "2026-01-01T00:00:00Z",
            "message" => "may belong to another book",
            "file" => "Books/kp2.epub",
            "work" => "01J9Z3K0000000000000000003",
            "workTitle" => "Cloud Native Patterns",
            "candidates" => [
              %{
                "work" => @kp,
                "title" => "Kubernetes Patterns",
                "confidence" => 0.86,
                "signals" => ["same title", "same author"]
              }
            ]
          },
          %{
            "id" => "r2",
            "kind" => "extraction-error",
            "createdAt" => "2026-01-02T00:00:00Z",
            "message" => "the text could not be read",
            "file" => "Books/broken.pdf",
            "work" => nil,
            "workTitle" => nil,
            "candidates" => []
          },
          %{
            "id" => "r3",
            "kind" => "weak-metadata",
            "createdAt" => "2026-01-03T00:00:00Z",
            "message" => "no title found",
            "file" => "Books/x.epub",
            "work" => nil,
            "workTitle" => nil,
            "candidates" => []
          }
        ]
      }
    })

    :ok
  end

  defgiven ~r/^shelf merges the review entry "(?<id>[^"]+)" into "(?<work>[^"]+)" and moves (?<n>\d+) files$/,
           %{id: id, work: work, n: n},
           _state do
    put_fixture("review.accept", %{
      "cases" => [
        %{
          "when" => %{"id" => id, "into" => work},
          "result" => %{"entry" => id, "into" => work, "movedFiles" => String.to_integer(n)}
        }
      ]
    })

    :ok
  end

  defgiven ~r/^shelf dismisses the review entry "(?<id>[^"]+)"$/, %{id: id}, _state do
    put_fixture("review.dismiss", %{
      "cases" => [
        %{"when" => %{"id" => id}, "result" => %{"entry" => id, "into" => nil, "movedFiles" => 0}}
      ]
    })

    :ok
  end

  defp file(work, name, size, pages, completeness) do
    %{
      "id" => work <> "~" <> name,
      "workId" => work,
      "title" => "Kubernetes Patterns",
      "name" => name,
      "path" => "Books/a/" <> name,
      "sizeBytes" => size,
      "pages" => pages,
      "completeness" => completeness
    }
  end

  defgiven ~r/^two groups of duplicate files$/, _vars, _state do
    use_fixtures(tmp_dir("duplicates"))
    start_pool([])

    put_fixture("duplicates.list", %{
      "result" => %{
        "total" => 2,
        "groups" => [
          %{
            "kind" => "identical",
            "format" => "epub",
            "keep" => 0,
            "files" => [
              file(@kp, "kp.epub", 1_048_576, 300, 7),
              file(@kp, "kp-copy.epub", 1_048_576, 300, 5)
            ]
          },
          %{
            "kind" => "same-format",
            "format" => "pdf",
            "keep" => 1,
            "files" => [file(@kp, "a.pdf", 2000, nil, nil), file(@kp, "b.pdf", 3000, nil, nil)]
          }
        ]
      }
    })

    :ok
  end

  defgiven ~r/^shelf splits the file "(?<id>[^"]+)" off into the work "(?<work>[^"]+)"$/,
           %{id: id, work: work},
           _state do
    put_fixture("files.split", %{
      "cases" => [
        %{
          "when" => %{"id" => id},
          "result" => %{
            "work" => @kp,
            "newWork" => work,
            "file" => "b.pdf",
            "folder" => "Books/b"
          }
        }
      ]
    })

    :ok
  end

  defgiven ~r/^a probable pair of works$/, _vars, _state do
    use_fixtures(tmp_dir("probable"))
    start_pool([])

    put_fixture("duplicates.list", %{"result" => %{"total" => 0, "groups" => []}})

    put_fixture("duplicates.probable", %{
      "result" => %{
        "total" => 1,
        "note" => nil,
        "pairs" => [
          %{
            "hamming" => 3,
            "cosine" => 0.93,
            "a" => %{
              "id" => @kp,
              "title" => "Kubernetes Patterns",
              "authors" => ["Bilgin Ibryam"],
              "folder" => "Books/a"
            },
            "b" => %{
              "id" => @es,
              "title" => "Kubernetes Patterns 2nd",
              "authors" => ["Bilgin Ibryam"],
              "folder" => "Books/b"
            }
          }
        ]
      }
    })

    :ok
  end

  defgiven ~r/^shelf merges the work "(?<from>[^"]+)" into "(?<id>[^"]+)" and moves (?<n>\d+) file$/,
           %{from: from, id: id, n: n},
           _state do
    put_fixture("works.merge", %{
      "cases" => [
        %{
          "when" => %{"id" => id, "from" => from},
          "result" => %{
            "id" => id,
            "merged" => from,
            "movedFiles" => String.to_integer(n),
            "leftoverFolder" => nil
          }
        }
      ]
    })

    :ok
  end
end
