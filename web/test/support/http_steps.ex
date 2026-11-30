defmodule ShelfWeb.HttpSteps do
  @moduledoc "Steps that more than one feature uses: the token and a plain HTTP request."
  use Cabbage.Feature

  defgiven ~r/^the app has the token "(?<token>[^"]+)"$/, %{token: token}, _state do
    ShelfWeb.Http.with_token(token)
    :ok
  end

  defgiven ~r/^the app has no token$/, _vars, _state do
    ShelfWeb.Http.with_token(nil)
    :ok
  end

  defwhen ~r/^I request "(?<path>[^"]+)"(?: without a token)?$/, %{path: path}, _state do
    {:ok, %{answer: ShelfWeb.Http.get(path)}}
  end

  defwhen ~r/^I request "(?<path>[^"]+)" with the bearer token "(?<token>[^"]+)"$/,
          %{path: path, token: token},
          _state do
    {:ok, %{answer: ShelfWeb.Http.get(path, [{"authorization", "Bearer " <> token}])}}
  end

  defwhen ~r/^I request "(?<path>[^"]+)" with the range "(?<range>[^"]+)"$/,
          %{path: path, range: range},
          _state do
    {:ok, %{answer: ShelfWeb.Http.get(path, [{"range", range}])}}
  end

  defwhen ~r/^I request "(?<path>[^"]+)" with the kept ETag$/, %{path: path}, %{kept_etag: etag} do
    {:ok, %{answer: ShelfWeb.Http.get(path, [{"if-none-match", etag}])}}
  end

  defgiven ~r/^I requested "(?<path>[^"]+)" and kept its ETag$/, %{path: path}, _state do
    answer = ShelfWeb.Http.get(path)
    {:ok, %{kept_etag: ShelfWeb.Http.header(answer, "etag")}}
  end

  defwhen ~r/^I post the place "(?<locator>[^"]*)" of the file "(?<id>[^"]+)"(?<csrf> without the CSRF token)?$/,
          %{locator: locator, id: id, csrf: csrf},
          _state do
    path = "/files/" <> URI.encode(id, &URI.char_unreserved?/1) <> "/progress"
    {:ok, %{answer: ShelfWeb.Http.post_json(path, %{"locator" => locator}, csrf: csrf != "")}}
  end

  defthen ~r/^the answer status is (?<status>\d+)$/, %{status: status}, %{answer: answer} do
    assert answer.status == String.to_integer(status)
  end

  defthen ~r/^the answer body is "(?<text>[^"]*)"$/, %{text: text}, %{answer: answer} do
    assert answer.resp_body == text
  end

  defthen ~r/^the answer header "(?<name>[^"]+)" is "(?<value>[^"]*)"$/,
          %{name: name, value: value},
          %{answer: answer} do
    assert ShelfWeb.Http.header(answer, name) == value
  end

  defthen ~r/^the answer header "(?<name>[^"]+)" starts with "(?<value>[^"]*)"$/,
          %{name: name, value: value},
          %{answer: answer} do
    assert String.starts_with?(ShelfWeb.Http.header(answer, name) || "", value)
  end

  defthen ~r/^the answer body starts with "(?<text>[^"]*)"$/, %{text: text}, %{answer: answer} do
    assert String.starts_with?(answer.resp_body, text)
  end

  defthen ~r/^the answer has an ETag$/, _vars, %{answer: answer} do
    assert ShelfWeb.Http.header(answer, "etag") =~ ~r/^".+"$/
    {:ok, %{kept_etag: ShelfWeb.Http.header(answer, "etag")}}
  end

  defthen ~r/^the answer body has (?<n>\d+) bytes$/, %{n: n}, %{answer: answer} do
    assert byte_size(answer.resp_body) == String.to_integer(n)
  end
end
