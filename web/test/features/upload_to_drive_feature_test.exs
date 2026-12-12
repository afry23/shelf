defmodule ShelfWeb.UploadToDriveFeatureTest do
  use Cabbage.Feature, file: "upload-to-drive.feature", async: false

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest
  import ShelfWeb.ShelfFixtures
  import_steps(ShelfWeb.HttpSteps)
  import_steps(ShelfWeb.LiveSteps)
  import_steps(ShelfWeb.FileSteps)

  @endpoint ShelfWebWeb.Endpoint

  setup do
    dir = tmp_dir("rclone")
    System.put_env("FAKE_RCLONE_DIR", dir)
    use_rclone(Path.expand("../support/fake_rclone.sh", __DIR__))
    on_exit(fn -> System.delete_env("FAKE_RCLONE_DIR") end)
    {:ok, %{view: nil, library: nil, rclone: dir, target: nil}}
  end

  defgiven ~r/^Drive is not set up$/, _vars, _state do
    set_up(nil)
  end

  defgiven ~r/^Drive is set up with the remote "(?<remote>[^"]+)"$/, %{remote: remote}, _state do
    set_up(remote)
  end

  defgiven ~r/^the file of the work "(?<id>[^"]+)" lies at "(?<place>[^"]+)" in the library$/,
           %{id: id, place: place},
           _state do
    dir = tmp_dir("drive")
    ShelfWeb.Http.with_library(dir)
    path = Path.join(dir, place)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, "content")
    [file] = ShelfWeb.FileSteps.fixtures()["works"][id]["files"]
    ShelfWeb.FileSteps.resolve(file, path)
    {:ok, %{target: path}}
  end

  defgiven ~r/^rclone is not installed$/, _vars, _state do
    use_rclone("/no/such/rclone")
  end

  defgiven ~r/^rclone fails with "(?<message>[^"]+)"$/, %{message: message}, %{rclone: dir} do
    File.write!(Path.join(dir, "fail"), message <> "\n")
    :ok
  end

  defgiven ~r/^rclone is slow$/, _vars, %{rclone: dir} do
    File.write!(Path.join(dir, "slow"), "")
    :ok
  end

  # The upload runs beside the page: this step waits for the answer, a plain click does not.
  defwhen ~r/^I upload with the "(?<label>[^"]+)" button$/, %{label: label}, %{view: view} do
    view |> element(ShelfWeb.LiveHelpers.button(label)) |> render_click()
    render_async(view, 5_000)
    :ok
  end

  defthen ~r/^rclone copies that file to "(?<destination>[^"]+)"$/,
          %{destination: destination},
          %{rclone: dir, target: target} do
    assert ["copyto", ^target, ^destination | _] =
             dir |> Path.join("args") |> File.read!() |> String.split("\n")

    :ok
  end

  defthen ~r/^rclone is not called$/, _vars, %{rclone: dir} do
    refute File.exists?(Path.join(dir, "args"))
    :ok
  end

  defp set_up(remote) do
    ShelfWeb.Http.with_settings(fn settings -> %{settings | drive: %{remote: remote}} end)
    :ok
  end

  defp use_rclone(command) do
    previous = Application.fetch_env!(:shelf_web, :rclone)
    Application.put_env(:shelf_web, :rclone, command)
    on_exit(fn -> Application.put_env(:shelf_web, :rclone, previous) end)
    :ok
  end
end
