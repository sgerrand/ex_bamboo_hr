# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build/Test/Lint Commands

- Setup environment: `mix setup`
- Run all tests: `mix test`
- Run single test: `mix test path/to/test_file.exs:line_number`
- Run specific test file: `mix test path/to/test_file.exs`
- Format code: `mix format`
- Check formatting (CI): `mix format --check-formatted`
- Static analysis: `mix credo`
- Type analysis: `mix dialyzer` (PLT stored under `priv/plts/`)
- Generate docs: `mix docs`
- Check unused deps: `mix deps.unlock --check-unused`
- Check endpoints against BambooHR's OpenAPI spec: `elixir scripts/spec_drift.exs [SPEC_URL_OR_PATH]`

## Spec drift check

- `scripts/spec_drift.exs` is a standalone script (it uses `Mix.install` for
  `req` and `yaml_elixir`), so it lives outside `lib/` and is not shipped to
  Hex. Don't run it with `mix run`.
- It reads `lib/**/*.ex`, finds every `Client.get/post/put/delete` call, and
  builds `{METHOD, "/<api_version>/path"}` keys. Interpolations and spec
  `{param}` names both become `{}`. If a call passes the path as a function
  parameter (like `Files.upload/6`), the script reads the literal from the
  callers in the same file. If it can't work out a path, it exits 2 —
  so don't pipe the path in (`"/x" |> Client.post(client, ...)`); pass
  it as the first argument, even when piping the result onward.
- It exits 1 when the client calls an endpoint that is missing from the spec
  or deprecated in it. Uncovered spec endpoints are listed for information
  only. To keep calling an endpoint the spec doesn't list, add it with a
  reason to `@allowed_unlisted`.
- Default spec source is `openapi.bamboohr.io`, which serves the same file
  that BambooHR's own SDKs record in `specs/spec-source.json`. It is newer
  than the `specs/public.yaml` copies in those SDK repos.
- `docs/openapi.yaml` is a separate, hand-written partial spec. The drift
  check does not use it.
- CI: `.github/workflows/spec-drift.yml` runs weekly, on manual dispatch, and
  on PRs that touch `lib/` or the script. It is not part of `required`, so
  upstream spec changes can't block merges. The report also goes to the job
  summary.

## Architecture

This is an Elixir client library for the BambooHR API, published as `bamboo_hr` on Hex.pm.

### Module Structure

**Dependency flow:**

```text
Company / Datasets / Employee / Files / Hiring / Metadata /      (resource modules)
Reports / Scheduling / Tables / TimeOff / TimeTracking
         ↓
      BambooHR.Client                          (HTTP routing + auth)
         ↓
   BambooHR.HTTPClient                         (behaviour + Req impl)
         ↓
         Req                                   (HTTP library)
```

- `BambooHR.Client` — Core struct (`t()`) holding `company_domain`, `auth`, `base_url`, `http_client`, `timeout`.
  All resource functions receive a `Client.t()` as first argument.
  `auth` is `{:api_key, key}` (Basic auth, `key:x` encoded) or
  `{:bearer, token}` (OAuth 2.0). `api_key:` in `new/1` is shorthand for
  the former; giving both `:auth` and `:api_key` raises.
  The two auth methods use different hosts and URL shapes, so a
  `base_url` written for one will not work for the other: API keys go to
  `{gateway}/{company_domain}/{version}{path}`, bearer tokens to
  `https://{company_domain}.bamboohr.com/api/{version}{path}` — the only
  server in BambooHR's spec, and what its own SDKs use. Whether bearer
  tokens also work on the gateway host is unverified, hence keeping the
  hosts split rather than moving everything to the subdomain.
  `BambooHR.OAuth.refresh_token/1` is a stateless refresh helper
  (`POST {subdomain}/token.php?request=token`); token storage and refresh
  scheduling stay with the caller.
  URL scheme: `{base_url}/{company_domain}/v1{path}`, or a different version
  segment if the caller passes `api_version:` in opts (one of `"v1"`
  (default), `"v1_1"`, `"v1_2"`, `"v2"` — validated, raises `ArgumentError`
  on anything else). `Client.get/3`, `Client.post/3`, `Client.patch/3`,
  `Client.put/3`, and `Client.delete/3` lock down `:method`, `:url`, `:headers`, and
  `:receive_timeout` against caller-supplied opts so resource modules can't
  accidentally drop auth headers.
- `BambooHR.HTTPClient` — Behaviour with a single `request/1` callback.
  The opts keyword list passed to implementations is documented in the
  behaviour's `@moduledoc`, including `:expose_headers` (surface response
  headers alongside the body — needed when a header, not the body, carries
  the useful data, e.g. a `Location` header) and `:raw_response` (skip
  JSON-decoding — needed for binary responses like file downloads).
  A decode error always gets the real response headers and status,
  whatever `:expose_headers` says, so it keeps the `X-Request-ID`.
  Prefer solving a resource's quirk in the resource module with the
  options that already exist. A new behaviour option breaks every
  custom client that hands its options to Req, since Req raises on an
  option it does not know; that is why a partial publish is spotted in
  `Scheduling`, not in `HTTPClient.Req`.
  `:retry` is in the behaviour's option list too, in Req's own terms
  only, so a custom client that hands it to Req works. `nil` means the
  client's own policy. `HTTPClient.Req.retry_unprocessed?/2` retries
  only what BambooHR certainly did not process (a `429`, a refused
  connection, `:nxdomain`, or Req's HTTP/2 `:unprocessed` and
  `:pool_not_available` errors). The default `retry?/2` retries those
  HTTP/2 errors for every method, like a `429`, so the strict policy
  never retries more than the default. Req checks `:retry` only once the response is in, and raises
  on a value it does not accept, so `HTTPClient.Req.retry_option/2`
  guards it for every caller: Req's older forms (`:safe`, `:never`, a
  1-arity function) are mapped to their newer ones, so a caller using
  them keeps its retries; a value Req does not accept becomes `false`,
  with a warning, and a function is wrapped so a bad result, a
  raise or a throw reads as `false`. An exit is not caught, so a crash
  in the function still spreads. `{:delay, ms}` with `:retry_delay`
  also set becomes `true`, since Req raises on that pair too.
  An option used in `lib/` but missing from that list is a bug: a
  custom client is written against it.
  An implementation must drop options it does not recognise rather than
  pass them on, because Req raises on an unknown option. Adding an
  option to the behaviour relies on this, so call it out in the commit
  message. `CHANGELOG.md` is generated from commit messages by
  release-please, so don't edit it by hand.
  `BambooHR.HTTPClient.Req` is the default implementation; tests use
  Bypass (a real local HTTP server) rather than mocking the behaviour.
- `BambooHR.Company`, `BambooHR.Datasets`, `BambooHR.Employee`,
  `BambooHR.Files`, `BambooHR.Hiring`, `BambooHR.Metadata`,
  `BambooHR.Reports`, `BambooHR.Scheduling`, `BambooHR.Tables`,
  `BambooHR.TimeOff`, `BambooHR.TimeTracking` — Resource modules that
  delegate to `Client.get/3`, `Client.post/3`, `Client.patch/3`,
  `Client.put/3`, or `Client.delete/3`.
  All public functions return `{:ok, data} | {:error, reason}`. `data` is
  the decoded JSON body — usually a map, occasionally `nil` (empty 2xx
  body) or a list/scalar.
  `BambooHR.Metadata` covers the `/meta/fields`, `/meta/tables`,
  `/meta/lists`, `/meta/time_off/types`, and `/meta/time_off/policies`
  endpoints used for field/type discovery.
  `BambooHR.TimeOff` covers employee-scoped time off endpoints (policies,
  balances, requests, history) — company-wide time off metadata (types,
  policy list) lives in `Metadata` instead, to keep the `/meta/` prefix
  grouped in one module. `get_employee_policies/2` and
  `assign_employee_policies/3` call the `v1.1` endpoints, which include
  manual and unlimited (non-accruing) policy types. The `..._v1_1` names
  are `@deprecated` delegates kept for callers of older versions.
  Time off request decisions use the `/time-off/requests/{id}` process
  endpoints — `approve_request/3`, `deny_request/3`, `cancel_request/2`.
  They return the updated request. `change_request_status/3` is a
  `@deprecated` wrapper that routes on `"status"` and maps `"note"` to
  `"managerNote"`.
  `BambooHR.Employee` covers single-employee reads and writes, the
  directory, the cursor-paginated `GET /employees` list, and
  `get_changed/3` (`GET /employees/changed`) for sync jobs — feed its
  `"latest"` back as the next `since`. Row-level change tracking for
  tabular fields lives in `Tables.get_changed_table_data/3` instead,
  keeping each module to its own resource. `list/2`
  returns one page; `stream/2` follows `meta.page.nextCursor` and emits
  `{:ok, employee}` per record, or a single `{:error, reason}` before
  halting, since public functions must not raise. BambooHR takes filters
  and pagination as bracketed query params (`filter[city]`, `page[limit]`),
  which Req does not build from nested maps, so `Employee` flattens them
  itself; list values are joined with commas.
  `BambooHR.Reports` covers only the current, non-deprecated Custom
  Reports endpoints (`/custom-reports`, `/custom-reports/{id}`). The
  older `/reports/custom` and `/reports/{id}` endpoints are deprecated,
  and their true replacement is the Datasets API, in `BambooHR.Datasets`.
  `BambooHR.Datasets` covers the current, non-deprecated Datasets
  endpoints only (`v1.2` catalog/field discovery, `v2` data querying) —
  the deprecated `v1`/`v1.1` Datasets variants are skipped, same reasoning
  as elsewhere in this client.
  `BambooHR.Files` covers both company and employee files — categories,
  upload (`:form_multipart`), metadata update, download (`:raw_response` +
  `:expose_headers`), and delete. File upload responses carry the created
  file's identity only in the `Location` header, same as `Employee.add/2`.
  `BambooHR.Tables` covers row-level CRUD on employee tabular fields (job
  info, compensation, custom tabular fields, etc.) — `table` is the raw
  table name string (e.g. `"jobInfo"`), discoverable via
  `Metadata.get_tabular_fields/1`. `create_table_row/4` and
  `update_table_row/5` call the `v1.1` endpoints; the spec marks the `v1`
  forms deprecated and describes `v1.1` as compatible with them.
  `BambooHR.Webhooks` covers webhook CRUD plus delivery logs and the
  `monitor_fields` / `post-fields` discovery endpoints. Webhooks belong to
  the credentials that created them — another user's webhook returns 403.
  `update/3` is a full replacement, so omitted fields revert to defaults.
  `create/2` is the only response carrying `privateKey` (used to verify
  deliveries); it cannot be fetched again.
  `verify_signature/4` checks an incoming delivery: HMAC-SHA256 of the raw
  body concatenated with the timestamp (body first, no separator),
  lowercase hex, compared with `:crypto.hash_equals/2`. Headers are
  `X-BambooHR-Signature` and `X-BambooHR-Timestamp`. That scheme is not in
  the OpenAPI spec — it comes from the PHP sample at
  <https://documentation.bamboohr.com/docs/webhooks>, and the test fixture
  is generated with Python's `hmac` so it does not just mirror our own
  implementation. Some third-party guides describe a Stripe-style
  `timestamp.body` string; that does not match BambooHR.
  `BambooHR.TimeTracking` covers two current families. The older
  `/time_tracking/*` endpoints are bulk and employee-scoped
  (`get_timesheet_entries/2`, `store_clock_entries/2`, `clock_in/3`,
  `clock_out/3`); the newer `/time-tracking/*` ones (hyphen) are REST
  per-record, with page-based paging and OData `filter`/`sort` strings
  passed straight through. Neither is deprecated and both address the
  same records, so an entry created via one is visible via the other.
  `create_clock_in/2` and `create_clock_out/2` are named apart from the
  older `clock_in/3` and `clock_out/3` on purpose — same idea, different
  request shape. `approve_timesheet/3` takes the timesheet's
  `hoursLastChangedAt` (sent as `lastChangedAt`) for optimistic
  concurrency; a stale value returns 409. Not `updatedAt` — that can lag
  behind changes to the hours.
  Projects and tasks live here too (`list_projects/2` and friends): same
  integer IDs and `page`/`pageSize` paging as the entry lists, so no
  separate module. `create_project/2` restores and updates a deleted
  project of the same name rather than erroring, returning that
  project's old ID; any other project of that name is a 409 instead,
  compared without regard to case or surrounding spaces. It is also the
  one endpoint in the group the spec gives
  no `basic` security, only the OAuth `time_tracking:project.write`
  scope — unverified against the real API, so the docstring warns
  rather than blocking API-key clients. `list_project_tasks/3` sends
  `:statuses` as repeated `statuses[]` params and defaults to active
  tasks only, though a `deletedAt` check in `:filter` overrides
  that default. `update_project/3` takes `"employeeIds"` as a full
  replacement, not an addition. The legacy `POST /time_tracking/projects`
  is deprecated upstream and skipped.
  Paged time tracking responses report `totalItems` and `totalPages`,
  not `total` (unlike `Employee.list/2`, which returns `meta.total`).
  Remaining uncovered time tracking endpoints: configurations, employee
  enrolments, imports, kiosks, time clocks and shift differentials,
  plus three older bulk ones — `/time_tracking/clock_entries/delete`,
  `/time_tracking/hour_entries/delete` and
  `/time_tracking/hour_entries/store`. None are deprecated. Scheduling
  is its own `/scheduling/` tree in the spec, not time tracking.
  `BambooHR.Breaks` covers meal and rest breaks — break policies, the
  breaks on them, employee assignment, per-employee views, and
  compliance assessments. Kept out of `TimeTracking` despite the shared
  `/time-tracking/` prefix: it is its own resource tree, its IDs are
  UUID strings rather than integers, and it pages with `:offset` /
  `:limit` instead of `:page` / `:page_size`. `update_policy/3` patches;
  `sync_policy/3` replaces the policy and everything attached to it.
  `assign_employees/3` adds, `set_employees/3` replaces.
  The `:effective` option on `list_employee_break_availabilities/3` must
  be `YYYY-MM-DDTHH:MM:SS` with no zone. `list_params/1` turns a `Date`,
  `NaiveDateTime` or `DateTime` into that form, since Req would put a
  space in place of the `T`. A `DateTime` keeps its local clock time and
  loses its zone, because the spec does not say which zone BambooHR uses.
  Bypass does not check the spec's patterns, so a test can pass with a
  value the real API rejects.
  `BambooHR.Scheduling` covers schedules, shifts, shift assessments, and
  the schedule PDF export. The PDF uses `:raw_response` and
  `:expose_headers`, like `Files` downloads.
  Remaining uncovered scheduling endpoints: open shifts
  (`GET /scheduling/open-shifts`) and shift claims (`GET` and `POST`
  `/scheduling/shift-claims`, `POST /scheduling/shift-claims/{claimId}/withdraw`).
  Schedule IDs are UUID strings. A shift ID can also be
  `<recurringShiftDefinitionId>_<recurrenceId>`, for a repeat that does
  not exist yet, so treat shift IDs as plain strings.
  `BambooHR.PathSegment.encode/1` (internal, `@moduledoc false`)
  percent-encodes every string ID before it goes into the path, so a
  `/`, `?` or `#` in one cannot change the endpoint or add query params.
  Encoding cannot help with an empty ID, `.` or `..`, so it returns an
  `:invalid_argument` error for those and `{:ok, segment}` for the rest.
  An empty ID would leave the path ending in `/`, which a router may
  serve as the list endpoint. `Scheduling` and `Breaks` use it. Other
  modules with string path segments (`Tables`' table name, `Datasets`'
  dataset name) still put them in as they are.
  The PDF endpoint takes OAuth only, not API keys. No other scheduling
  endpoint is like that. BambooHR renders the PDF on request, so a big
  schedule can take longer than the 15s default timeout. A failed render
  returns `500`. A `GET` retries both by default, and each retry renders
  again. So `get_schedule_pdf/5` defaults to `retry: :unprocessed`,
  which it sends as `&HTTPClient.Req.retry_unprocessed?/2`: it still
  waits out a `429` and retries a refused connection, but not a `500`
  or a timeout. A caller can pass `false`, `:unprocessed`,
  `:safe_transient`, `:transient`, or a 2-arity function. Any other
  value returns `:invalid_argument` before the request is sent. No
  other request option is passed on.
  Options may be a keyword list, a map or `nil`. Nothing else about
  them is let through quietly. Each public function reads its options
  once with `keyword/1`, which turns away any other shape, and a key
  given twice: `opts[key]` reads only the first, so with
  `defaults ++ overrides` the override would be lost. Then
  `build_params/3`, which takes the list `keyword/1` returned, checks
  that every key is one the function knows and every value can go in a
  query string (text, a number, an
  atom, a date or date-time, or a flat list of those). A failure
  returns `{:error, %BambooHR.Error{reason: :invalid_argument}}` and no
  request is sent. Dropping an unknown key instead would let a misspelt
  filter return everything. A string key in a map counts as unknown. A
  `MapSet` or a nested list would raise inside Req's query encoding.
  The specs say so through
  `t:BambooHR.Scheduling.opts/0`; keep a spec as wide as what the
  function reads, or Dialyzer rejects a call the code supports.
  The PDF wants repeated `employeeIds[]` params, not a comma-joined
  list. Plug parses the `[]` suffix back into a list, which is what the
  test checks. `split_lists/2` splits a list filter given as a string,
  like `"10, 20"`, into trimmed pieces in both `list_shifts/2` and the
  PDF, so the same string means the same in each and an empty piece
  (`"10,"`) gets `:empty_filter` instead of going out as `ids=10,`.
  `:filter` is never split: it is an OData string. The PDF window takes a
  `Date` as well as a string. It does not go through `build_params/3`,
  so `check_window/1` turns away a blank one itself.
  `publish_shifts/2` can half-succeed: BambooHR answers 207 when only
  some shifts published. The HTTP client cannot see that, so
  `publish_shifts/2` asks for `expose_headers: true` and turns any
  success with a non-empty `"failed"` into a `:partial_publish` error
  with status 207. `{:ok, _}` always means every shift published. The
  error's `:body` is the result encoded as JSON again (or `inspect/1` of
  it, if a custom client handed back something JSON cannot hold), and
  the headers give it the request ID. That is the one place `:body` is
  not the raw response, and the 207 is assumed, since the behaviour
  does not hand back a 2xx status; both are documented in
  `BambooHR.Error` and `publish_shifts/2`. `raw_response: true` would
  keep the raw body but still not the status, and it changes `Accept`
  to `*/*`. Telemetry records the call as
  `:ok`, because the HTTP request itself succeeded. `shiftIds` takes 1
  to 100 IDs; BambooHR answers 422 outside that, and the client does
  not check.
  Enum values are lowercase (`planned`, `published`; `instance`,
  `future`, `all` for `recurrenceEditOption`). `color` is 6 hex digits
  with no `#`. A publish failure is keyed `shiftId`, not `id`.
  `update_shift/3` needs `recurrenceEditOption` when the shift already
  repeats. It also takes `updatedAt` as an optimistic-concurrency check
  (a stale value gives `:conflict`). `list_shifts/2` returns only planned
  and published shifts unless `:statuses` says otherwise. A bare
  `employee_ids: nil` means no filter; `[nil]` means unassigned shifts.
  Shift `start` and `end` are UTC; `timezone` is a separate field for
  display. `format_value/1` turns a `DateTime`, `NaiveDateTime` or
  `Date` into an ISO-8601 date-time in whole seconds. Without it, Req
  would put a space where the `T` goes — the same trap as
  `Breaks.format_param/1`. A value with no zone is read as UTC, because
  the spec wants an offset. A `Date` as `:end` becomes `23:59:59` UTC
  that day, so the last day is included. In another zone, `23:59:59`
  UTC falls earlier in the local day. A caller who needs the whole local
  day passes a zoned `DateTime`.
  `build_params/3` keeps an explicit `false`. An empty list is never
  sent and never dropped: sent, BambooHR reads an empty `ids` as a
  filter and ignores all the others; dropped, the filter is gone and
  everything comes back. So a filter given as `[]` returns
  `{:error, %BambooHR.Error{reason: :empty_filter}}` without a request.
  So does `""`, a string of spaces, or a list holding one: they all go
  out as `ids=`, and `String.split("", ",")` gives `[""]`, not `[]`.
  The filters are the keys in `@filters`. An empty value for any other
  option, such as `:sort` or `:page`, is not a filter, so it returns
  `:invalid_argument` instead.
  `nil` is how a caller says "no filter". `nil` in `:employee_ids`
  becomes the string `"null"`, which is how the spec asks for unassigned
  shifts. `check_nil_items/1` rejects `nil` in any other list with
  `:invalid_argument`: there it is a missing value, and `ids=a,null`
  would quietly change what comes back.
  The date and list formatting here is one of four copies with
  different rules: `Breaks.format_param/1` drops the zone where this
  keeps it, `TimeTracking.list_params/1` drops `false` where this keeps
  it, and only this module turns away unknown options.
  Bypass accepts any value, so check doc examples against the spec.
  `BambooHR.Hiring` covers the Applicant Tracking System (ATS): job
  applications, statuses, locations, hiring leads, job openings, and
  candidates. `create_candidate/5` and `create_job_opening/7` use
  `:form_multipart` like `Files` uploads, but return a JSON body directly
  (`candidateId`/`jobOpeningId`) rather than a `Location` header.

### Testing Patterns

- Bypass library mocks the HTTP layer at the TCP level for integration-style tests.
- Resource-module tests `use BambooHR.BypassCase` (in `test/support/bypass_case.ex`)
  which provides `bypass` and `config` (a `Client.t()` pointing at the local
  Bypass port) in the test context.
- Tests run `async: true`.
- To test a path that only a custom `BambooHR.HTTPClient` reaches (one
  that ignores `:expose_headers`, or one that hands its options to Req),
  define a small fake module in the test. `request/1` runs in the test's own process,
  so the fake can read its canned response from `Process.get/1`.
- Telemetry handlers are global, so a test's handler also sees events
  from other async tests. Attach with `&__MODULE__.forward_telemetry/4`
  and `{self(), ref}` in `client_test.exs`: it forwards only events fired
  from the test's own process. An anonymous handler also logs a
  "local function" warning.

## Code Style Guidelines

- All public functions must have `@spec` type specs and `@doc` documentation.
- `BambooHR.Client` has `doctest BambooHR.Client` enabled in
  `client_test.exs`; the doctests in `Client.new/1` are real and will run in
  CI — keep struct field order in sync with `defstruct` or they'll fail.
- Handle errors with pattern matching; never raise from public API functions.
- Every failure is `{:error, %BambooHR.Error{}}` — see `lib/bamboo_hr/error.ex`.
  `BambooHR.HTTPClient.Req` builds it with `from_response/3` (non-2xx),
  `from_exception/1` (transport), `from_decode_error/4` (bad JSON in a
  2xx). A resource module may also build one itself:
  `from_partial_success/4` for a 2xx that is not a clean success (a 207
  publish), or a bare struct for a request it will not send (`:empty_filter` and `:invalid_argument`
  in `Scheduling`). Those have a `nil` status, like a transport error,
  but a retry cannot help, so never treat a `nil` status alone as "try
  again". Callers match on `:reason`, not the status code. The struct is a
  `defexception`, so `Exception.message/1` works and callers may raise it,
  but the client never does. It also picks up BambooHR's diagnostic
  headers: `x-bamboohr-error-message` / `X-BambooHR-Message` into
  `:message`, and `X-Request-ID` into `:request_id`. Telemetry stop
  metadata carries `:status` (nil for transport failures) and the reason
  atom.
- No Ecto in this project — remove the `has_many`/`belongs_to` guideline if it appears elsewhere.
- BambooHR's public docs (`documentation.bamboohr.com`) are JS-rendered and
  mostly 404 or return empty content through WebFetch/WebSearch. To verify
  exact endpoint paths, methods, and request/response shapes, fetch
  `specs/public.yaml` (an OpenAPI spec) from the
  `BambooHR/bhr-api-python` GitHub repo instead — it's the authoritative,
  machine-readable source and is kept current with the real API.

## CI

- Test matrix: Elixir 1.17/1.18/1.19/1.20 × OTP 26/27/28/29.
  The excludes follow Elixir's own support table (1.17 and 1.18: OTP
  25-27; 1.19: 26-28; 1.20: 27-29), so 1.17+28, 1.17+29, 1.18+28,
  1.18+29, 1.19+29 and 1.20+26 are skipped. OTP 25 is not tested: it
  no longer gets fixes from the Erlang team. When adding a new Elixir
  or OTP version, check that table in Elixir's
  `compatibility-and-deprecations.md`.
  The test job only compiles and runs tests; every cell does the same.
- `lint` is its own job: `mix deps.get --check-locked`,
  `mix format --check-formatted`, `mix deps.unlock --check-unused` and
  `mix credo --strict`. It fetches all deps, not just `--only test`, so
  the lock and unused-dep checks see the whole `mix.lock`.
  `mix deps.get --check-locked` is the fetch step itself and runs on
  every run, cache hit or not. Never put a plain `mix deps.get` before
  it: that rewrites a stale `mix.lock`, and the check then passes.
- `coverage`, `dialyzer`, `docs`, and `lint` are separate jobs pinned to
  `.tool-versions` (currently Elixir 1.20.5-otp-29 / OTP 29.1.2).
  `dialyzer`, `docs`, and `lint` are in the `required` job's `needs:`
  list; `coverage` is not.
- `required` is the one job branch protection checks. It needs `test`,
  `docs`, `dialyzer`, `lint`, and `lint-markdown`. It runs with `if: always()` and
  exits 1 if any of those failed, was cancelled, or was skipped. Both
  parts matter: without `if: always()` a failed dependency would leave
  `required` skipped, and branch protection treats a skipped check as not
  failed. The job reads `needs.*.result` and nothing else, so it runs with
  `permissions: {}`.
- Compilation, tests, and docs all use `--warnings-as-errors`.
- Dialyzer PLTs are cached at `priv/plts/` and keyed by OS / OTP / Elixir /
  `mix.lock` hash in CI.
- Every cache key uses the versions `setup-beam` actually installed
  (`steps.setup-beam.outputs.otp-version` / `elixir-version`), not the
  matrix values like `1.20`. That way a new patch release starts with a
  fresh `_build` instead of reusing one built by the older patch. Any
  new job that caches `_build` needs `id: setup-beam` on its setup step.
- `actionlint` runs shellcheck on `run:` blocks.
  Use `# shellcheck disable=SC1010` for `mix do` steps (false positive — `do` is a Mix keyword, not a shell keyword).

## Development Setup

- Install dev tooling and activate hooks: `./bin/setup && mix setup`
- `./bin/setup` installs actionlint and check-jsonschema via Homebrew, plus
  `mado` from the `akiomik/mado` tap.
- `mix setup` runs `deps.get` then `git_hoox.install` to activate the
  pre-commit hooks managed by the [`git_hoox`](https://hex.pm/packages/git_hoox) Hex package.
- Pre-commit hook config lives in `.git_hoox.exs` at the repo root. Hooks run
  in parallel (`parallel: true`) and use `git_hoox`'s native `files:` glob plus
  `{staged_files}` substitution — a near one-to-one port of the previous
  Lefthook config.
- Inspect resolved config with `mix git_hoox.list`; validate it with
  `mix git_hoox.doctor`.
- Markdown lint uses [`mado`](https://github.com/akiomik/mado) — Rust, CommonMark/GFM,
  drop-in for most `markdownlint` rules.
  CI uses the `akiomik/mado@<sha> # v0.3.0` action; default invocation is `mado check .`.
  `mado.toml` at repo root excludes `CHANGELOG.md`.

## Git Flow

- Branch naming: `feature-description-ticket-id`
- PRs should include tests and documentation updates

At the end of every change, update CLAUDE.md with anything useful that would have been helpful at the start.
