defmodule BambooHR.TimeTrackingTest do
  use BambooHR.HTTPCase, async: true

  describe "get_timesheet_entries/2" do
    test "successfully retrieves timesheet entries", %{config: config} do
      params = %{
        "start" => "2024-01-01",
        "end" => "2024-01-31",
        "employeeIds" => "123,124"
      }

      timesheet_data = %{
        "entries" => [
          %{
            "id" => "1",
            "employeeId" => "123",
            "date" => "2024-01-15",
            "hours" => 8.0,
            "note" => "Regular work day"
          },
          %{
            "id" => "2",
            "employeeId" => "124",
            "date" => "2024-01-15",
            "hours" => 7.5,
            "note" => "Half day"
          }
        ]
      }

      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/time_tracking/timesheet_entries",
        fn conn ->
          assert conn.query_string == "employeeIds=123%2C124&end=2024-01-31&start=2024-01-01"

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(timesheet_data))
        end
      )

      assert {:ok, ^timesheet_data} = BambooHR.TimeTracking.get_timesheet_entries(config, params)
    end

    test "handles error when retrieving timesheet entries", %{config: config} do
      params = %{
        "start" => "2024-01-01",
        "end" => "2024-01-31"
      }

      error_response = %{"error" => "Invalid date range"}

      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/time_tracking/timesheet_entries",
        fn conn ->
          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(400, Jason.encode!(error_response))
        end
      )

      assert {:error, %{status: 400, body: body}} =
               BambooHR.TimeTracking.get_timesheet_entries(config, params)

      assert Jason.decode!(body) == error_response
    end
  end

  describe "store_clock_entries/2" do
    test "successfully stores timesheet clock entries", %{config: config} do
      entries = [
        %{
          "employeeId" => "123",
          "date" => "2024-01-15",
          "start" => "09:00:00",
          "end" => "17:00:00",
          "note" => "Regular work day"
        },
        %{
          "employeeId" => "124",
          "date" => "2024-01-15",
          "start" => "09:00:00",
          "end" => "13:00:00",
          "note" => "Half day"
        }
      ]

      expect_request(
        "POST",
        "/api/gateway.php/test_company/v1/time_tracking/clock_entries/store",
        fn conn ->
          body = Req.Test.raw_body(conn)
          assert Jason.decode!(body) == %{"items" => entries}

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"message" => "Entries stored successfully"}))
        end
      )

      assert {:ok, %{"message" => "Entries stored successfully"}} =
               BambooHR.TimeTracking.store_clock_entries(config, entries)
    end

    test "handles error when storing timesheet clock entries", %{config: config} do
      entries = [
        %{
          "employeeId" => "123",
          "date" => "2024-01-15",
          "start" => "invalid_time",
          "end" => "17:00:00"
        }
      ]

      error_response = %{"error" => "Invalid time format"}

      expect_request(
        "POST",
        "/api/gateway.php/test_company/v1/time_tracking/clock_entries/store",
        fn conn ->
          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(400, Jason.encode!(error_response))
        end
      )

      assert {:error, %{status: 400, body: body}} =
               BambooHR.TimeTracking.store_clock_entries(config, entries)

      assert Jason.decode!(body) == error_response
    end
  end

  describe "clock_in/3" do
    test "successfully clocks in employee", %{config: config} do
      employee_id = 123

      clock_data = %{
        "date" => "2024-01-15",
        "start" => "09:00",
        "timezone" => "America/New_York",
        "projectId" => "456",
        "taskId" => "789",
        "note" => "Starting work on project X"
      }

      expect_request(
        "POST",
        "/api/gateway.php/test_company/v1/time_tracking/employees/#{employee_id}/clock_in",
        fn conn ->
          body = Req.Test.raw_body(conn)
          assert Jason.decode!(body) == clock_data

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"message" => "Successfully clocked in"}))
        end
      )

      assert {:ok, %{"message" => "Successfully clocked in"}} =
               BambooHR.TimeTracking.clock_in(config, employee_id, clock_data)
    end

    test "handles error when clocking in employee", %{config: config} do
      employee_id = 123

      clock_data = %{
        "date" => "2024-01-15",
        "start" => "09:00",
        "timezone" => "Invalid/Timezone"
      }

      error_response = %{"error" => "Invalid timezone"}

      expect_request(
        "POST",
        "/api/gateway.php/test_company/v1/time_tracking/employees/#{employee_id}/clock_in",
        fn conn ->
          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(400, Jason.encode!(error_response))
        end
      )

      assert {:error, %{status: 400, body: body}} =
               BambooHR.TimeTracking.clock_in(config, employee_id, clock_data)

      assert Jason.decode!(body) == error_response
    end
  end

  describe "clock_out/3" do
    test "successfully clocks out employee", %{config: config} do
      employee_id = 123

      clock_data = %{
        "date" => "2024-01-15",
        "end" => "17:00",
        "timezone" => "America/New_York"
      }

      expect_request(
        "POST",
        "/api/gateway.php/test_company/v1/time_tracking/employees/#{employee_id}/clock_out",
        fn conn ->
          body = Req.Test.raw_body(conn)
          assert Jason.decode!(body) == clock_data

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"message" => "Successfully clocked out"}))
        end
      )

      assert {:ok, %{"message" => "Successfully clocked out"}} =
               BambooHR.TimeTracking.clock_out(config, employee_id, clock_data)
    end

    test "handles error when clocking out employee", %{config: config} do
      employee_id = 123

      clock_data = %{
        "date" => "2024-01-15",
        # Invalid time
        "end" => "25:00",
        "timezone" => "America/New_York"
      }

      error_response = %{"error" => "Invalid time format"}

      expect_request(
        "POST",
        "/api/gateway.php/test_company/v1/time_tracking/employees/#{employee_id}/clock_out",
        fn conn ->
          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(400, Jason.encode!(error_response))
        end
      )

      assert {:error, %{status: 400, body: body}} =
               BambooHR.TimeTracking.clock_out(config, employee_id, clock_data)

      assert Jason.decode!(body) == error_response
    end
  end

  describe "list_clock_entries/2" do
    test "lists a page of clock entries", %{config: config} do
      page = %{
        "data" => [%{"id" => 1, "employeeId" => 123}],
        "meta" => %{"page" => 1, "pageSize" => 50, "totalItems" => 1, "totalPages" => 1}
      }

      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/time-tracking/clock-entries",
        fn conn ->
          assert conn.query_string == ""

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(page))
        end
      )

      assert {:ok, ^page} = BambooHR.TimeTracking.list_clock_entries(config)
    end

    test "passes filter, sort and paging as query params", %{config: config} do
      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/time-tracking/clock-entries",
        fn conn ->
          conn = Plug.Conn.fetch_query_params(conn)

          assert conn.query_params == %{
                   "filter" => "employeeId eq 123",
                   "sort" => "start desc",
                   "page" => "2",
                   "pageSize" => "10"
                 }

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"data" => []}))
        end
      )

      assert {:ok, %{"data" => []}} =
               BambooHR.TimeTracking.list_clock_entries(config,
                 filter: "employeeId eq 123",
                 sort: "start desc",
                 page: 2,
                 page_size: 10
               )
    end
  end

  describe "create_clock_entry/2" do
    test "creates an entry", %{config: config} do
      entry_data = %{
        "employeeId" => 123,
        "start" => "2024-01-15T09:00:00-05:00",
        "end" => "2024-01-15T17:00:00-05:00",
        "timezone" => "America/New_York"
      }

      expect_request(
        "POST",
        "/api/gateway.php/test_company/v1/time-tracking/clock-entries",
        fn conn ->
          body = Req.Test.raw_body(conn)
          assert Jason.decode!(body) == entry_data

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(201, Jason.encode!(%{"id" => 1}))
        end
      )

      assert {:ok, %{"id" => 1}} = BambooHR.TimeTracking.create_clock_entry(config, entry_data)
    end

    test "surfaces a timesheet conflict", %{config: config} do
      expect_request(
        "POST",
        "/api/gateway.php/test_company/v1/time-tracking/clock-entries",
        fn conn -> Plug.Conn.resp(conn, 409, "") end
      )

      assert {:error, %BambooHR.Error{reason: :conflict}} =
               BambooHR.TimeTracking.create_clock_entry(config, %{})
    end
  end

  describe "get_clock_entry/2" do
    test "retrieves an entry", %{config: config} do
      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/time-tracking/clock-entries/1",
        fn conn ->
          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"id" => 1}))
        end
      )

      assert {:ok, %{"id" => 1}} = BambooHR.TimeTracking.get_clock_entry(config, 1)
    end
  end

  describe "update_clock_entry/3" do
    test "sends a PATCH with only the changed fields", %{config: config} do
      expect_request(
        "PATCH",
        "/api/gateway.php/test_company/v1/time-tracking/clock-entries/1",
        fn conn ->
          body = Req.Test.raw_body(conn)
          assert Jason.decode!(body) == %{"note" => "Corrected"}

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"id" => 1, "note" => "Corrected"}))
        end
      )

      assert {:ok, %{"note" => "Corrected"}} =
               BambooHR.TimeTracking.update_clock_entry(config, 1, %{"note" => "Corrected"})
    end
  end

  describe "delete_clock_entry/2" do
    test "deletes an entry", %{config: config} do
      expect_request(
        "DELETE",
        "/api/gateway.php/test_company/v1/time-tracking/clock-entries/1",
        fn conn -> Plug.Conn.resp(conn, 204, "") end
      )

      assert {:ok, nil} = BambooHR.TimeTracking.delete_clock_entry(config, 1)
    end
  end

  describe "create_clock_in/2 and create_clock_out/2" do
    test "clocks an employee in", %{config: config} do
      clock_in_data = %{"employeeId" => 123, "timezone" => "America/New_York"}

      expect_request(
        "POST",
        "/api/gateway.php/test_company/v1/time-tracking/clock-ins",
        fn conn ->
          body = Req.Test.raw_body(conn)
          assert Jason.decode!(body) == clock_in_data

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(201, Jason.encode!(%{"id" => 1, "end" => nil}))
        end
      )

      assert {:ok, %{"id" => 1, "end" => nil}} =
               BambooHR.TimeTracking.create_clock_in(config, clock_in_data)
    end

    test "clocks an employee out", %{config: config} do
      expect_request(
        "POST",
        "/api/gateway.php/test_company/v1/time-tracking/clock-outs",
        fn conn ->
          body = Req.Test.raw_body(conn)
          assert Jason.decode!(body) == %{"employeeId" => 123}

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"id" => 1}))
        end
      )

      assert {:ok, %{"id" => 1}} =
               BambooHR.TimeTracking.create_clock_out(config, %{"employeeId" => 123})
    end

    test "surfaces a conflict when the employee is not clocked in", %{config: config} do
      expect_request(
        "POST",
        "/api/gateway.php/test_company/v1/time-tracking/clock-outs",
        fn conn -> Plug.Conn.resp(conn, 409, "") end
      )

      assert {:error, %BambooHR.Error{reason: :conflict}} =
               BambooHR.TimeTracking.create_clock_out(config, %{"employeeId" => 123})
    end
  end

  describe "hour entries" do
    test "lists hour entries", %{config: config} do
      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/time-tracking/hour-entries",
        fn conn ->
          conn = Plug.Conn.fetch_query_params(conn)
          assert conn.query_params == %{"pageSize" => "10"}

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"data" => []}))
        end
      )

      assert {:ok, %{"data" => []}} =
               BambooHR.TimeTracking.list_hour_entries(config, page_size: 10)
    end

    test "creates an hour entry", %{config: config} do
      entry_data = %{"employeeId" => 123, "date" => "2024-01-15", "hours" => 8}

      expect_request(
        "POST",
        "/api/gateway.php/test_company/v1/time-tracking/hour-entries",
        fn conn ->
          body = Req.Test.raw_body(conn)
          assert Jason.decode!(body) == entry_data

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(201, Jason.encode!(%{"id" => 5}))
        end
      )

      assert {:ok, %{"id" => 5}} = BambooHR.TimeTracking.create_hour_entry(config, entry_data)
    end

    test "retrieves an hour entry", %{config: config} do
      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/time-tracking/hour-entries/5",
        fn conn ->
          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"id" => 5}))
        end
      )

      assert {:ok, %{"id" => 5}} = BambooHR.TimeTracking.get_hour_entry(config, 5)
    end

    test "updates an hour entry", %{config: config} do
      expect_request(
        "PATCH",
        "/api/gateway.php/test_company/v1/time-tracking/hour-entries/5",
        fn conn ->
          body = Req.Test.raw_body(conn)
          assert Jason.decode!(body) == %{"hours" => 7.5}

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"id" => 5, "hours" => 7.5}))
        end
      )

      assert {:ok, %{"hours" => 7.5}} =
               BambooHR.TimeTracking.update_hour_entry(config, 5, %{"hours" => 7.5})
    end

    test "deletes an hour entry", %{config: config} do
      expect_request(
        "DELETE",
        "/api/gateway.php/test_company/v1/time-tracking/hour-entries/5",
        fn conn -> Plug.Conn.resp(conn, 204, "") end
      )

      assert {:ok, nil} = BambooHR.TimeTracking.delete_hour_entry(config, 5)
    end
  end

  describe "timesheets" do
    test "lists timesheets", %{config: config} do
      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/time-tracking/timesheets",
        fn conn ->
          conn = Plug.Conn.fetch_query_params(conn)
          assert conn.query_params == %{"filter" => "status eq 'OPEN'"}

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"data" => [%{"id" => 9}]}))
        end
      )

      assert {:ok, %{"data" => [%{"id" => 9}]}} =
               BambooHR.TimeTracking.list_timesheets(config, filter: "status eq 'OPEN'")
    end

    test "retrieves a timesheet", %{config: config} do
      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/time-tracking/timesheets/9",
        fn conn ->
          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"id" => 9}))
        end
      )

      assert {:ok, %{"id" => 9}} = BambooHR.TimeTracking.get_timesheet(config, 9)
    end

    test "retrieves a timesheet summary", %{config: config} do
      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/time-tracking/timesheets/9/summary",
        fn conn ->
          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"regularHours" => 40}))
        end
      )

      assert {:ok, %{"regularHours" => 40}} =
               BambooHR.TimeTracking.get_timesheet_summary(config, 9)
    end

    test "approves a timesheet", %{config: config} do
      expect_request(
        "POST",
        "/api/gateway.php/test_company/v1/time-tracking/timesheet-approvals",
        fn conn ->
          body = Req.Test.raw_body(conn)

          assert Jason.decode!(body) == %{
                   "timesheetId" => 9,
                   "lastChangedAt" => "2024-01-15T17:00:00Z"
                 }

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"id" => 9, "status" => "APPROVED"}))
        end
      )

      assert {:ok, %{"status" => "APPROVED"}} =
               BambooHR.TimeTracking.approve_timesheet(config, 9, "2024-01-15T17:00:00Z")
    end

    test "surfaces a stale approval", %{config: config} do
      expect_request(
        "POST",
        "/api/gateway.php/test_company/v1/time-tracking/timesheet-approvals",
        fn conn -> Plug.Conn.resp(conn, 409, "") end
      )

      assert {:error, %BambooHR.Error{reason: :conflict}} =
               BambooHR.TimeTracking.approve_timesheet(config, 9, "2024-01-15T16:00:00Z")
    end
  end

  describe "projects" do
    test "lists projects", %{config: config} do
      page = %{
        "data" => [%{"id" => 3, "name" => "Website rebuild"}],
        "meta" => %{"page" => 1, "pageSize" => 100, "totalItems" => 1, "totalPages" => 1}
      }

      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/time-tracking/projects",
        fn conn ->
          conn = Plug.Conn.fetch_query_params(conn)
          assert conn.query_params == %{"filter" => "billable eq true"}

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(page))
        end
      )

      assert {:ok, ^page} =
               BambooHR.TimeTracking.list_projects(config, filter: "billable eq true")
    end

    test "sends no query params without options", %{config: config} do
      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/time-tracking/projects",
        fn conn ->
          assert conn.query_string == ""

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"data" => []}))
        end
      )

      assert {:ok, %{"data" => []}} = BambooHR.TimeTracking.list_projects(config)
    end

    test "creates a project", %{config: config} do
      expect_request(
        "POST",
        "/api/gateway.php/test_company/v1/time-tracking/projects",
        fn conn ->
          body = Req.Test.raw_body(conn)
          assert Jason.decode!(body) == %{"name" => "Website rebuild"}

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(201, Jason.encode!(%{"id" => 3, "name" => "Website rebuild"}))
        end
      )

      assert {:ok, %{"id" => 3}} =
               BambooHR.TimeTracking.create_project(config, %{"name" => "Website rebuild"})
    end

    test "retrieves a project", %{config: config} do
      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/time-tracking/projects/3",
        fn conn ->
          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"id" => 3, "employeeIds" => [123]}))
        end
      )

      assert {:ok, %{"id" => 3, "employeeIds" => [123]}} =
               BambooHR.TimeTracking.get_project(config, 3)
    end

    test "updates a project", %{config: config} do
      expect_request(
        "PATCH",
        "/api/gateway.php/test_company/v1/time-tracking/projects/3",
        fn conn ->
          body = Req.Test.raw_body(conn)
          assert Jason.decode!(body) == %{"archived" => true}

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"id" => 3, "archived" => true}))
        end
      )

      assert {:ok, %{"archived" => true}} =
               BambooHR.TimeTracking.update_project(config, 3, %{"archived" => true})
    end

    test "deletes a project", %{config: config} do
      expect_request(
        "DELETE",
        "/api/gateway.php/test_company/v1/time-tracking/projects/3",
        fn conn -> Plug.Conn.resp(conn, 204, "") end
      )

      assert {:ok, nil} = BambooHR.TimeTracking.delete_project(config, 3)
    end

    test "surfaces a name clash", %{config: config} do
      expect_request(
        "POST",
        "/api/gateway.php/test_company/v1/time-tracking/projects",
        fn conn -> Plug.Conn.resp(conn, 409, "") end
      )

      assert {:error, %BambooHR.Error{reason: :conflict}} =
               BambooHR.TimeTracking.create_project(config, %{"name" => "Website rebuild"})
    end
  end

  describe "project tasks" do
    test "sends no statuses when none are given", %{config: config} do
      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/time-tracking/projects/3/tasks",
        3,
        fn conn ->
          assert conn.query_string == ""

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"data" => [%{"id" => 7}]}))
        end
      )

      for opts <- [[], [statuses: []], [statuses: nil]] do
        assert {:ok, %{"data" => [%{"id" => 7}]}} =
                 BambooHR.TimeTracking.list_project_tasks(config, 3, opts)
      end
    end

    test "sends statuses as repeated params", %{config: config} do
      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/time-tracking/projects/3/tasks",
        fn conn ->
          conn = Plug.Conn.fetch_query_params(conn)

          # Plug parses the `[]` suffix back into a list, which is what
          # BambooHR expects from repeated statuses[] parameters.
          assert conn.query_params == %{
                   "statuses" => ["active", "deleted"],
                   "pageSize" => "50"
                 }

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"data" => []}))
        end
      )

      assert {:ok, %{"data" => []}} =
               BambooHR.TimeTracking.list_project_tasks(config, 3,
                 statuses: ["active", "deleted"],
                 page_size: 50
               )
    end

    test "accepts a single status as a string", %{config: config} do
      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/time-tracking/projects/3/tasks",
        fn conn ->
          conn = Plug.Conn.fetch_query_params(conn)
          assert conn.query_params == %{"statuses" => ["deleted"]}

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"data" => []}))
        end
      )

      assert {:ok, %{"data" => []}} =
               BambooHR.TimeTracking.list_project_tasks(config, 3, statuses: "deleted")
    end

    test "keeps statuses alongside filter and sort", %{config: config} do
      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/time-tracking/projects/3/tasks",
        fn conn ->
          conn = Plug.Conn.fetch_query_params(conn)

          assert conn.query_params == %{
                   "statuses" => ["active", "deleted"],
                   "filter" => "billable eq true",
                   "sort" => "name"
                 }

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"data" => []}))
        end
      )

      assert {:ok, %{"data" => []}} =
               BambooHR.TimeTracking.list_project_tasks(config, 3,
                 statuses: ["active", "deleted"],
                 filter: "billable eq true",
                 sort: "name"
               )
    end

    test "creates a task", %{config: config} do
      expect_request(
        "POST",
        "/api/gateway.php/test_company/v1/time-tracking/projects/3/tasks",
        fn conn ->
          body = Req.Test.raw_body(conn)
          assert Jason.decode!(body) == %{"name" => "Design"}

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(201, Jason.encode!(%{"id" => 7, "projectId" => 3}))
        end
      )

      assert {:ok, %{"id" => 7}} =
               BambooHR.TimeTracking.create_project_task(config, 3, %{"name" => "Design"})
    end

    test "retrieves a task", %{config: config} do
      expect_request(
        "GET",
        "/api/gateway.php/test_company/v1/time-tracking/tasks/7",
        fn conn ->
          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"id" => 7}))
        end
      )

      assert {:ok, %{"id" => 7}} = BambooHR.TimeTracking.get_task(config, 7)
    end

    test "updates a task", %{config: config} do
      expect_request(
        "PATCH",
        "/api/gateway.php/test_company/v1/time-tracking/tasks/7",
        fn conn ->
          body = Req.Test.raw_body(conn)
          assert Jason.decode!(body) == %{"billable" => false}

          conn
          |> Plug.Conn.put_resp_header("content-type", "application/json")
          |> Plug.Conn.resp(200, Jason.encode!(%{"id" => 7, "billable" => false}))
        end
      )

      assert {:ok, %{"billable" => false}} =
               BambooHR.TimeTracking.update_task(config, 7, %{"billable" => false})
    end

    test "surfaces a duplicate task name", %{config: config} do
      expect_request(
        "POST",
        "/api/gateway.php/test_company/v1/time-tracking/projects/3/tasks",
        fn conn -> Plug.Conn.resp(conn, 409, "") end
      )

      assert {:error, %BambooHR.Error{reason: :conflict}} =
               BambooHR.TimeTracking.create_project_task(config, 3, %{"name" => "Design"})
    end

    test "deletes a task", %{config: config} do
      expect_request(
        "DELETE",
        "/api/gateway.php/test_company/v1/time-tracking/tasks/7",
        fn conn -> Plug.Conn.resp(conn, 204, "") end
      )

      assert {:ok, nil} = BambooHR.TimeTracking.delete_task(config, 7)
    end
  end
end
