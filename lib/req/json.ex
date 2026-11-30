defmodule Req.JSON do
  @moduledoc """
  JSON decoding using Elixir's `JSON` module.

  This module is used by `Req.Decode` on `.json`, `application/json`,
  and `application/vnd.api+json`.
  """

  @callback encode_to_iodata!(term()) :: iodata()

  @callback decode(binary()) :: {:ok, term()} | {:error, term()}

  @callback decode_start(binary(), term(), map()) ::
              {:continue, term()} | {term(), term(), binary()}

  @callback decode_continue(binary() | :end_of_input, term()) ::
              {:continue, term()} | {term(), term(), binary()}

  @behaviour __MODULE__

  @impl true
  def encode_to_iodata!(term), do: JSON.encode_to_iodata!(term)

  @impl true
  def decode(binary), do: JSON.decode(binary)

  @impl true
  def decode_start(binary, acc, decoders), do: :json.decode_start(binary, acc, decoders)

  @impl true
  def decode_continue(data, state), do: :json.decode_continue(data, state)

  @doc false
  def decode_init(:buffer, req) do
    json_library = req.options[:json_library] || __MODULE__
    {:continue, state} = json_library.decode_start("", nil, %{null: nil})
    {:buffer, json_library, state}
  end

  def decode_init(:stream, _req) do
    :stream
  end

  @doc false
  def decode_chunk({:buffer, :done, _decoded} = state, data) do
    decode_trailing(state, data)
  end

  def decode_chunk({:buffer, json_library, state}, data) do
    case json_library.decode_continue(data, state) do
      {:continue, state} ->
        {:ok, nil, {:buffer, json_library, state}}

      {decoded, _acc = nil, rest} ->
        decode_trailing({:buffer, :done, decoded}, rest)
    end
  rescue
    err in ErlangError ->
      {:error, %JSON.DecodeError{message: err_message(err.original)}}
  end

  def decode_chunk(:stream, data) do
    {:ok, data, :stream}
  end

  @doc false
  def decode_finish({:buffer, :done, decoded}) do
    {:ok, decoded}
  end

  def decode_finish({:buffer, json_library, state}) do
    {decoded, nil, ""} = json_library.decode_continue(:end_of_input, state)
    {:ok, decoded}
  rescue
    err in ErlangError ->
      {:error, %JSON.DecodeError{message: err_message(err.original)}}
  end

  def decode_finish(:stream) do
    {:ok, nil}
  end

  @doc false
  def decode_close(_state) do
    :ok
  end

  defp decode_trailing(state, <<ws, rest::binary>>) when ws in [?\s, ?\t, ?\n, ?\r] do
    decode_trailing(state, rest)
  end

  defp decode_trailing(state, "") do
    {:ok, nil, state}
  end

  defp decode_trailing(_state, <<byte, _::binary>>) do
    {:error, %JSON.DecodeError{message: err_message({:invalid_byte, byte})}}
  end

  defp err_message(:unexpected_end) do
    "unexpected end of JSON binary"
  end

  defp err_message({:invalid_byte, byte}) do
    "invalid byte #{byte}"
  end

  defp err_message({:unexpected_sequence, bytes}) do
    "unexpected sequence #{inspect(bytes)}"
  end
end
