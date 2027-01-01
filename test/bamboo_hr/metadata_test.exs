defmodule BambooHR.MetadataTest do
  use BambooHR.HTTPCase, async: true

  describe "get_fields/1" do
    test "successfully retrieves field metadata", %{config: config} do
      fields_data = %{
        "fields" => [
          %{
            "id" => "1",
            "name" => "firstName",
            "type" => "text",
            "description" => "First name"
          },
          %{
            "id" => "2",
            "name" => "lastName",
            "type" => "text",
            "description" => "Last name"
          }
        ]
      }

      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/meta/fields",
        fn conn ->
          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(fields_data))
        end
      )

      assert {:ok, ^fields_data} = BambooHR.Metadata.get_fields(config)
    end

    test "handles unauthorised error", %{config: config} do
      error_response = %{"error" => "Unauthorized"}

      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/meta/fields",
        fn conn ->
          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(401, Jason.encode!(error_response))
        end
      )

      assert {:error, %{status: 401, body: body}} =
               BambooHR.Metadata.get_fields(config)

      assert Jason.decode!(body) == error_response
    end
  end

  describe "get_tabular_fields/1" do
    test "successfully retrieves tabular field metadata", %{config: config} do
      tabular_data = %{
        "tabularFields" => [
          %{
            "id" => "employmentStatus",
            "name" => "Employment Status",
            "type" => "list",
            "description" => "History of employment status changes"
          }
        ]
      }

      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/meta/tables",
        fn conn ->
          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(tabular_data))
        end
      )

      assert {:ok, ^tabular_data} = BambooHR.Metadata.get_tabular_fields(config)
    end

    test "handles forbidden error", %{config: config} do
      error_response = %{"error" => "Forbidden"}

      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/meta/tables",
        fn conn ->
          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(403, Jason.encode!(error_response))
        end
      )

      assert {:error, %{status: 403, body: body}} =
               BambooHR.Metadata.get_tabular_fields(config)

      assert Jason.decode!(body) == error_response
    end
  end

  describe "get_lists/1" do
    test "successfully retrieves list field metadata", %{config: config} do
      lists_data = %{
        "items" => [
          %{
            "fieldId" => "1610",
            "alias" => "department",
            "manageable" => "yes",
            "name" => "Department",
            "options" => [
              %{
                "id" => "1",
                "name" => "Engineering",
                "archived" => "no",
                "createdDate" => "2024-01-01"
              }
            ]
          }
        ]
      }

      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/meta/lists",
        fn conn ->
          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(lists_data))
        end
      )

      assert {:ok, ^lists_data} = BambooHR.Metadata.get_lists(config)
    end

    test "handles not-found error", %{config: config} do
      error_response = %{"error" => "Not Found"}

      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/meta/lists",
        fn conn ->
          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(404, Jason.encode!(error_response))
        end
      )

      assert {:error, %{status: 404, body: body}} =
               BambooHR.Metadata.get_lists(config)

      assert Jason.decode!(body) == error_response
    end
  end

  describe "get_time_off_types/2" do
    test "successfully retrieves time off types", %{config: config} do
      types_data = [%{"id" => 1, "name" => "Vacation", "icon" => "calendar"}]

      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/meta/time_off/types",
        fn conn ->
          assert conn.query_string == ""

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(types_data))
        end
      )

      assert {:ok, ^types_data} = BambooHR.Metadata.get_time_off_types(config)
    end

    test "forwards optional mode param", %{config: config} do
      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/meta/time_off/types",
        fn conn ->
          assert conn.query_string == "mode=request"

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!([]))
        end
      )

      assert {:ok, []} = BambooHR.Metadata.get_time_off_types(config, %{"mode" => "request"})
    end
  end

  describe "get_time_off_policies/1" do
    test "successfully retrieves company time off policies", %{config: config} do
      policies_data = [
        %{"id" => 4, "timeOffTypeId" => 1, "name" => "Standard Vacation", "type" => "accruing"}
      ]

      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/meta/time_off/policies",
        fn conn ->
          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(policies_data))
        end
      )

      assert {:ok, ^policies_data} = BambooHR.Metadata.get_time_off_policies(config)
    end
  end
end
