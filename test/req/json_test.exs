defmodule Req.JSONTest do
  use Req.Case, async: true

  @tag skip: adapter() == :httpc
  test "success" do
    %{req: req} =
      serve(fn conn ->
        conn
        |> put_resp_content_type("application/json")
        |> send_resp_chunked([~s|{"message":|, ~s|"Hello, World!"}|])
      end)

    resp = Req.stream!(req)
    assert resp.status == 200
    assert resp.body == %{"message" => "Hello, World!"}

    {:ok, resp, acc} =
      Req.stream(
        req,
        [],
        fn data, _resp, acc -> {:cont, [data | acc]} end
      )

    assert resp.status == 200
    assert resp.body == nil
    assert acc == ["\"Hello, World!\"}", "{\"message\":"]
  end

  @tag skip: adapter() == :httpc
  test "bad json - unexpected end" do
    %{req: req} =
      serve(fn conn ->
        conn
        |> put_resp_content_type("application/json")
        |> send_resp_chunked([~s|{"message":|, ~s|"Hello"|])
      end)

    {:error, err, resp} = Req.stream(req)
    assert %JSON.DecodeError{} = err
    assert Exception.message(err) == "unexpected end of JSON binary"
    assert resp.status == 200
    assert resp.body == ""

    {:ok, resp, acc} =
      Req.stream(req, [], fn data, _resp, acc -> {:cont, [data | acc]} end)

    assert resp.status == 200
    assert resp.body == nil
    assert acc == ["\"Hello\"", "{\"message\":"]
  end

  @tag skip: adapter() == :httpc
  test "bad json - trailing bytes" do
    %{req: req} =
      serve(fn conn ->
        conn
        |> put_resp_content_type("application/json")
        |> send_resp_chunked([~s|{"message":"Hello"}x|])
      end)

    {:error, err, resp} = Req.stream(req)
    assert err == %JSON.DecodeError{message: "invalid byte 120"}
    assert resp.status == 200
    assert resp.body == ""

    %{req: req} =
      serve(fn conn ->
        conn
        |> put_resp_content_type("application/json")
        |> send_resp_chunked([~s|{"message":"Hello"}|, " \n", "x"])
      end)

    {:error, err, resp} = Req.stream(req)
    assert err == %JSON.DecodeError{message: "invalid byte 120"}
    assert resp.status == 200
    assert resp.body == ""

    %{req: req} =
      serve(fn conn ->
        conn
        |> put_resp_content_type("application/json")
        |> send_resp_chunked([~s|{"message":"Hello"}|, " \n"])
      end)

    resp = Req.stream!(req)
    assert resp.status == 200
    assert resp.body == %{"message" => "Hello"}
  end

  test "bad json - invalid sequence" do
    %{req: req} =
      serve(fn conn ->
        conn
        |> put_resp_content_type("application/json")
        |> send_resp_chunked([~s|{"message":|, ~s|"\x01"|])
      end)

    {:error, err, resp} = Req.stream(req)
    assert %JSON.DecodeError{} = err
    assert Exception.message(err) == "invalid byte 1"
    assert resp.status == 200
    assert resp.body == ""
  end
end

defmodule TestJSON do
  @behaviour Req.JSON

  @impl true
  def encode_to_iodata!(term), do: JSON.encode_to_iodata!(term)

  @impl true
  def decode(binary), do: JSON.decode(binary)

  @impl true
  def decode_start(binary, acc, decoders), do: :json.decode_start(binary, acc, decoders)

  @impl true
  def decode_continue(data, state), do: :json.decode_continue(data, state)
end

defmodule Req.JSONContractTest do
  use Req.Case,
    async: true,
    parameterize: [
      %{options: []},
      %{options: [json_library: Glazer.JSON]},
      %{options: [json_library: TestJSON]}
    ]

  test "contract: encoding", %{options: options} do
    pid = self()

    plug = fn conn ->
      {:ok, body, conn} = read_body(conn)
      send(pid, {:body, body})
      send_resp(conn, 200, "ok")
    end

    Req.request!([plug: plug, json: %{a: [1, nil]}] ++ options)
    assert_received {:body, body}
    assert JSON.decode!(body) == %{"a" => [1, nil]}
  end

  test "contract: decoding", %{options: options} do
    plug = fn conn ->
      Req.Test.json(conn, %{a: [1, nil]})
    end

    assert Req.request!([plug: plug] ++ options).body == %{"a" => [1, nil]}

    plug = fn conn ->
      conn
      |> put_resp_content_type("application/x-ndjson")
      |> send_resp(200, ~s({"a":1}\n{"b":null}\n))
    end

    assert Req.request!([plug: plug] ++ options).body == [%{"a" => 1}, %{"b" => nil}]
  end
end
