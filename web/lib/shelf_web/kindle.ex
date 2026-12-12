defmodule ShelfWeb.Kindle do
  @moduledoc """
  Send to Kindle (F-APP-25): a file of a work goes by e-mail to the Kindle address, over the SMTP server of the
  settings. Amazon has no interface for this other than e-mail. shelf only says where the file is.
  """

  alias ShelfWeb.{Files, Settings}

  # What Amazon takes of the formats of shelf (MOBI and AZW3 are refused), the preferred one first.
  @formats ["epub", "pdf"]
  @types %{"epub" => "application/epub+zip", "pdf" => "application/pdf"}
  @max_bytes 50_000_000
  @timeout 60_000

  @doc "True when the settings name the Kindle address, the sender and the SMTP server."
  def configured?, do: Settings.kindle().smtp_host != nil

  @doc "The files of a work that can be sent: EPUB before PDF, no notes files."
  def sendable(files) do
    for format <- @formats,
        file <- files,
        file["format"] == format and file["role"] == "book",
        do: file
  end

  @doc "Sends one file of the work. Answers `{:ok, address}` or `{:error, message}`."
  def send_file(book, file) do
    settings = Settings.kindle()

    with {:ok, path} <- Files.path(file["id"]),
         {:ok, content} <- read(path, file["name"]),
         :ok <- deliver(email(settings, book, file, content)) do
      {:ok, settings.address}
    end
  end

  @doc "The options of `gen_smtp` for the settings."
  def smtp_options do
    %{smtp_host: host, smtp_port: port, smtp_security: security} = settings = Settings.kindle()

    base = [
      relay: host,
      port: port,
      ssl: security == "tls",
      tls: if(security == "starttls", do: :always, else: :never),
      # The server of the settings is the server: no search for its MX records.
      no_mx_lookups: true,
      retries: 0,
      timeout: @timeout
    ]

    base ++ certificate(security, host) ++ login(settings)
  end

  # gen_smtp takes the options of a connection that is TLS from the start and of STARTTLS under different keys.
  defp certificate("none", _host), do: []
  defp certificate("tls", host), do: [sockopts: verify(host)]
  defp certificate("starttls", host), do: [tls_options: verify(host)]

  defp verify(host) do
    [
      verify: :verify_peer,
      cacerts: :public_key.cacerts_get(),
      server_name_indication: String.to_charlist(host),
      depth: 5,
      customize_hostname_check: [
        match_fun: :public_key.pkix_verify_hostname_match_fun(:https)
      ]
    ]
  end

  defp login(%{smtp_username: nil}), do: [auth: :never]

  defp login(%{smtp_username: username, smtp_password: password}),
    do: [auth: :always, username: username, password: password]

  defp read(path, name) do
    with {:ok, %File.Stat{size: size}} when size <= @max_bytes <- File.stat(path),
         {:ok, content} <- File.read(path) do
      {:ok, content}
    else
      {:ok, %File.Stat{}} ->
        {:error, "#{name} is too large for Send to Kindle (50 MB at most)."}

      _ ->
        {:error, "#{name} could not be read."}
    end
  end

  defp email(settings, book, file, content) do
    attachment =
      Swoosh.Attachment.new({:data, content},
        filename: attachment_name(book["title"], file["format"]),
        content_type: @types[file["format"]],
        type: :attachment
      )

    Swoosh.Email.new()
    |> Swoosh.Email.from(settings.from)
    |> Swoosh.Email.to(settings.address)
    |> Swoosh.Email.subject(one_line(book["title"]))
    |> Swoosh.Email.text_body("Sent by shelf.")
    |> Swoosh.Email.attachment(attachment)
  end

  # Amazon takes the file name as the title of a PDF.
  defp attachment_name(title, format) do
    name =
      title
      |> one_line()
      |> String.replace(~r/[\/\\:*?"<>|]/u, " ")
      |> String.replace(~r/\s+/u, " ")
      |> String.trim()
      |> String.slice(0, 120)

    if(name == "", do: "book", else: name) <> "." <> format
  end

  # No control character gets into a header of the mail.
  defp one_line(text), do: String.replace(text || "", ~r/[\x00-\x1f\x7f]+/u, " ")

  defp deliver(email) do
    adapter = Application.fetch_env!(:shelf_web, :mail_adapter)
    options = if adapter == Swoosh.Adapters.SMTP, do: smtp_options(), else: []

    case Swoosh.Mailer.deliver(email, [adapter: adapter] ++ options) do
      {:ok, _} ->
        :ok

      {:error, reason} ->
        {:error, "The mail server did not take the message: #{describe(reason)}"}
    end
  end

  # The shapes of gen_smtp nest the reason; none of them carries the password.
  defp describe({kind, reason}) when kind in [:retries_exceeded, :no_more_hosts, :send],
    do: describe(reason)

  defp describe({:missing_requirement, _host, what}),
    do: "the server does not offer what the settings ask for (#{what})"

  defp describe({kind, _host, reason})
       when kind in [:permanent_failure, :temporary_failure, :network_failure],
       do: describe(reason)

  defp describe({:error, reason}), do: describe(reason)
  defp describe({:tls_alert, _}), do: "the certificate of the server was not accepted"
  defp describe(:tls_failed), do: "the TLS connection failed"
  defp describe(:auth_failed), do: "the login failed"

  defp describe(reason) when reason in [:econnrefused, :nxdomain, :timeout, :ehostunreach],
    do: "the server is not reachable (#{reason})"

  defp describe(text) when is_binary(text) or is_list(text),
    do: text |> to_string() |> String.trim()

  defp describe(other), do: inspect(other)
end
