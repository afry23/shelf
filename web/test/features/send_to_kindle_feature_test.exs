defmodule ShelfWeb.SendToKindleFeatureTest do
  use Cabbage.Feature, file: "send-to-kindle.feature", async: false

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import ShelfWeb.ShelfFixtures
  import Swoosh.TestAssertions
  import_steps(ShelfWeb.HttpSteps)
  import_steps(ShelfWeb.LiveSteps)

  @endpoint ShelfWebWeb.Endpoint

  setup do
    {:ok, %{view: nil, library: nil}}
  end

  defgiven ~r/^Kindle is not set up$/, _vars, _state do
    set_up(%{})
  end

  defgiven ~r/^Kindle is set up with the address "(?<address>[^"]+)" and the sender "(?<from>[^"]+)"$/,
           %{address: address, from: from},
           _state do
    set_up(%{address: address, from: from, smtp_host: "smtp.example.org"})
  end

  defgiven ~r/^Kindle is set up with the security "(?<security>[^"]+)" on port (?<port>\d+)$/,
           %{security: security, port: port},
           _state do
    set_up(%{
      address: "me@kindle.com",
      from: "me@example.org",
      smtp_host: "smtp.example.org",
      smtp_port: String.to_integer(port),
      smtp_security: security
    })
  end

  defgiven ~r/^the work "(?<id>[^"]+)" has only the files "(?<names>[^"]+)"$/,
           %{id: id, names: names},
           _state do
    files =
      for name <- String.split(names, ", ") do
        %{
          "id" => id <> "~" <> name,
          "name" => name,
          "format" => name |> Path.extname() |> String.trim_leading("."),
          "sizeBytes" => 5000,
          "pages" => nil,
          "progress" => nil,
          "role" => "book"
        }
      end

    works = fixtures()["works"]
    put_fixture("works", put_in(works[id]["files"], files))
    :ok
  end

  defgiven ~r/^the files of the work "(?<id>[^"]+)" are in the library$/, %{id: id}, _state do
    dir = tmp_dir("kindle")
    ShelfWeb.Http.with_library(dir)

    for file <- fixtures()["works"][id]["files"] do
      path = Path.join(dir, file["name"])
      File.write!(path, "content of " <> file["name"])
      resolve(file, path)
    end

    {:ok, %{library: dir}}
  end

  defgiven ~r/^the library file "(?<name>[^"]+)" has (?<bytes>\d+) bytes$/,
           %{name: name, bytes: bytes},
           %{library: dir} do
    {:ok, io} = File.open(Path.join(dir, name), [:read, :write])
    {:ok, _} = :file.position(io, String.to_integer(bytes))
    :ok = :file.truncate(io)
    :ok = File.close(io)
    :ok
  end

  defgiven ~r/^shelf resolves the file of the work "(?<id>[^"]+)" to a path outside the library$/,
           %{id: id},
           _state do
    ShelfWeb.Http.with_library(tmp_dir("kindle"))
    outside = Path.join(tmp_dir("outside"), "secret.epub")
    File.write!(outside, "secret")
    [file] = fixtures()["works"][id]["files"]
    resolve(file, outside)
    :ok
  end

  defgiven ~r/^the mail server is slow$/, _vars, _state do
    use_adapter(ShelfWeb.SlowMailAdapter)
  end

  defgiven ~r/^the mail server refuses with "(?<text>[^"]+)"$/, %{text: text}, _state do
    use_adapter(ShelfWeb.RefusingMailAdapter)
    reply = {:permanent_failure, ~c"smtp.example.org", text <> "\r\n"}
    Application.put_env(:shelf_web, :mail_failure, {:no_more_hosts, reply})
    on_exit(fn -> Application.delete_env(:shelf_web, :mail_failure) end)
    :ok
  end

  # The reasons as gen_smtp gives them.
  @failures %{
    "login" => {:no_more_hosts, {:permanent_failure, ~c"smtp.example.org", :auth_failed}},
    "certificate" =>
      {:retries_exceeded,
       {:network_failure, ~c"smtp.example.org",
        {:error, {:tls_alert, {:bad_certificate, ~c"selfsigned_peer"}}}}},
    "starttls" => {:no_more_hosts, {:missing_requirement, ~c"smtp.example.org", :tls}},
    "handshake" => {:no_more_hosts, {:temporary_failure, ~c"smtp.example.org", :tls_failed}},
    "refused" =>
      {:retries_exceeded, {:network_failure, ~c"smtp.example.org", {:error, :econnrefused}}}
  }

  defgiven ~r/^the mail server fails with "(?<failure>[^"]+)"$/, %{failure: failure}, _state do
    use_adapter(ShelfWeb.RefusingMailAdapter)
    Application.put_env(:shelf_web, :mail_failure, Map.fetch!(@failures, failure))
    on_exit(fn -> Application.delete_env(:shelf_web, :mail_failure) end)
    :ok
  end

  # The mail goes out beside the page: this step waits for the answer, a plain click does not.
  defwhen ~r/^I send with the "(?<label>[^"]+)" button$/, %{label: label}, %{view: view} do
    view |> element(ShelfWeb.LiveHelpers.button(label)) |> render_click()
    render_async(view)
    :ok
  end

  defthen ~r/^the mail is sent from "(?<from>[^"]+)" to "(?<to>[^"]+)"$/,
          %{from: from, to: to},
          _state do
    assert_received {:email, email}
    assert {_, ^from} = email.from
    assert [{_, ^to}] = email.to
    send(self(), {:email, email})
    :ok
  end

  defthen ~r/^the mail has the attachment "(?<name>[^"]+)" of type "(?<type>[^"]+)"$/,
          %{name: name, type: type},
          _state do
    assert_email_sent(fn email ->
      assert [attachment] = email.attachments
      assert attachment.filename == name
      assert attachment.content_type == type
      assert Swoosh.Attachment.get_content(attachment) =~ "content of "
    end)

    :ok
  end

  defthen ~r/^no mail is sent$/, _vars, _state do
    assert_no_email_sent()
    :ok
  end

  defthen ~r/^the mail connection uses ssl "(?<ssl>[^"]+)" and STARTTLS "(?<tls>[^"]+)"$/,
          %{ssl: ssl, tls: tls},
          _state do
    options = ShelfWeb.Kindle.smtp_options()
    assert Atom.to_string(options[:ssl]) == ssl
    assert Atom.to_string(options[:tls]) == tls
    :ok
  end

  defthen ~r/^the certificate of the mail server is (?<checked>checked|not checked)$/,
          %{checked: checked},
          _state do
    options = ShelfWeb.Kindle.smtp_options()
    checks = if options[:ssl], do: options[:sockopts], else: options[:tls_options]

    case checked do
      "checked" ->
        assert checks[:verify] == :verify_peer
        assert checks[:server_name_indication] == ~c"smtp.example.org"

      "not checked" ->
        assert checks == nil
    end

    :ok
  end

  defp set_up(values) do
    ShelfWeb.Http.with_settings(fn settings ->
      %{settings | kindle: Map.merge(ShelfWeb.Config.kindle_defaults(), values)}
    end)

    :ok
  end

  defp use_adapter(adapter) do
    previous = Application.fetch_env!(:shelf_web, :mail_adapter)
    Application.put_env(:shelf_web, :mail_adapter, adapter)
    on_exit(fn -> Application.put_env(:shelf_web, :mail_adapter, previous) end)
    :ok
  end

  defp resolve(file, path) do
    put_fixture("files.resolve:" <> file["id"], %{
      "result" => %{"path" => path, "name" => file["name"], "format" => file["format"]}
    })
  end

  defp fixtures, do: System.fetch_env!("FAKE_SHELF_FIXTURES") |> File.read!() |> JSON.decode!()
end
