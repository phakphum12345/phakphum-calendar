# Device-level integration tests

Application-flow journeys that use deterministic API/provider fakes live in
`test/` so the standard Linux and Windows `flutter test` quality suites run
them on every pull request.

Keep this directory for tests that genuinely require a running application on
a device, browser, or platform integration. Such tests must have an explicit
CI device/browser runner before they are treated as required acceptance.
