defmodule BambooHR.HTTPCase do
  @moduledoc """
  Shared `ExUnit.CaseTemplate` for tests that send requests through
  `BambooHR.HTTPClient.Req`.

  `test/test_helper.exs` makes Req send every request to `Req.Test`, so
  nothing reaches the network. Set the expected requests with
  `expect_request/4`. A test fails if an expected request is not made, or
  if it makes one that is not expected.

  Each test gets `config`, a `BambooHR.Client.t()`. Tests run
  `async: true`.
  """

  use ExUnit.CaseTemplate

  @stub BambooHR.HTTPClient.Req

  using do
    quote do
      import BambooHR.HTTPCase, only: [expect_request: 3, expect_request: 4]
    end
  end

  setup do
    Req.Test.verify_on_exit!()

    config =
      BambooHR.Client.new(
        company_domain: "test_company",
        api_key: "test_key",
        base_url: "http://localhost/api/gateway.php"
      )

    {:ok, config: config}
  end

  @doc """
  Expects `times` requests with this method and path, and answers them with
  `fun`. Expected requests must be made in the order they are set.
  """
  @spec expect_request(String.t(), String.t(), pos_integer(), (Plug.Conn.t() -> Plug.Conn.t())) ::
          term()
  def expect_request(method, path, times \\ 1, fun) do
    Req.Test.expect(@stub, times, fn conn ->
      assert {conn.method, conn.request_path} == {method, path}
      fun.(conn)
    end)
  end
end
