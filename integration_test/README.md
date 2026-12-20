# Device-level integration tests

Application-flow journeys that use deterministic API/provider fakes live in
`test/` so the standard Linux and Windows `flutter test` quality suites run
them on every pull request.

Keep this directory for tests that genuinely require a running application on
a device, browser, or platform integration. Such tests must have an explicit
CI device/browser runner before they are treated as required acceptance.

The PDFium text-layer integration test requires the Linux app runner (not a
plain test VM). Linux CI installs `xvfb` and runs the focused test before the
release build:

```sh
FLUTTER_PDFIUM_BUILD_DIR=build/linux \
  bash scripts/ci/run-flutter-pdfium-retry.sh \
  xvfb-run -a flutter test -d linux integration_test/pdf_roster_text_layer_integration_test.dart
```

The retry wrapper may clear only the generated Linux build directory when the
PDFium native-asset bootstrap reports its specific transient failure. Other
test failures remain blocking.
