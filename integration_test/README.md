# Device-level integration tests

Application-flow journeys that use deterministic API/provider fakes live in
`test/` so the standard Linux and Windows `flutter test` quality suites run
them on every pull request.

Keep this directory for tests that genuinely require a running application on
a device, browser, or platform integration. Such tests must have an explicit
CI device/browser runner before they are treated as required acceptance.

The PDFium text-layer integration tests live here because `flutter test` runs
in a plain test VM and does not package the native `libpdfium` runtime. The
Linux CI runner executes them in the Linux Flutter app with:

```sh
FLUTTER_PDFIUM_BUILD_DIR=build/linux bash scripts/ci/run-flutter-pdfium-retry.sh \
  xvfb-run -a flutter test -d linux integration_test
```

Keep byte-size validation and all other PDFium-independent cases in `test/`;
real PDFium document opening, text extraction and page geometry belong in this
device-level suite.