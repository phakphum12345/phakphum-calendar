# Public Google Authentication — Readiness and External Actions

- Status: not verified for general public users
- Source-reconciled backend identity/tenant and email-verification caveats: [API security and authorization matrix](domain/API_SECURITY_AND_AUTHORIZATION_MATRIX_2026-11-30.md).
- Existing architecture decision: `docs/adr/ADR-0005-google-authentication.md`
- Existing setup guide: `docs/GOOGLE_SETUP.md`

## 1. Important distinction

Google authentication has two separate responsibilities:

1. **Identity** — sign the user into the application and identify the account.
2. **Authorization** — obtain permission to call Google APIs such as Calendar, Drive, Sheets, and Contacts.

A user should not need to grant every optional data scope merely to sign in. Request API scopes only when the user starts the feature that needs them, and explain the purpose.

## 2. Current repository observations

- The user-facing OAuth Client ID entry flow has been removed. The app expects application-owner build/deployment configuration; ordinary users only sign in with their own Google accounts.
- `GoogleAuthService` is the single `GoogleAuthGateway`; `GoogleAuthenticationService` is a compatibility adapter that delegates to that gateway and does not create another `GoogleSignIn` lifecycle.
- Basic identity sign-in does not request Calendar/Drive/Sheets/Contacts scopes. Feature scopes are requested through the shared gateway when the corresponding feature is used.
- The inspected iOS and macOS `Info.plist` files still contain placeholder client IDs and URL schemes. Runtime readiness now fails closed when the iOS/macOS compile-time client ID is missing or invalid; this is a diagnostic improvement, not proof that the native redirect is configured.
- Web OAuth readiness also rejects a missing or malformed owner-configured Web client ID. Windows/Linux native sign-in remains unsupported.
- The accepted ADR requires platform adapters, one app-facing session model, incremental scopes, secure token storage, and no plugin-specific account types leaking into application services.
- A successful compile or a sign-in test using the project owner/tester account is insufficient evidence for public-user readiness.

## 3. Required implementation

- [x] Route sign-in/sign-out/current-user/session handling through one `GoogleAuthGateway`; the legacy authentication service is only an adapter.
- [x] Keep basic identity sign-in separate from optional Calendar/Drive/Sheets/Contacts access.
- Use least-privilege scopes and incremental consent.
- Handle consent cancellation, denied scopes, revoked grants, token expiry, re-consent, offline/provider failures, and sign-out.
- Keep tokens and secrets out of logs, repository files, build artifacts, and insecure preferences.
- Use secure platform storage for long-lived credentials; fail safely if secure storage is unavailable.
- Configure and test each platform independently. Do not label an unsupported platform as Google-auth capable.
- [x] Keep OAuth client configuration in application-owner build/deployment configuration. Do not expose a Client ID text field or browser-local Client ID persistence to end users.
- [x] Fail closed with owner-action guidance when Web, iOS, or macOS client IDs are missing or malformed; native URL-scheme and console configuration still require owner verification.
- Maintain privacy disclosures and explain what data each optional permission enables.

## 4. Platform acceptance

| Platform | Required verification |
|---|---|
| Web / GitHub Pages | Exact production origin, redirect URI, popup/redirect lifecycle, refresh/re-consent, sign-out, and API scope consent |
| Android | Correct package name and signing certificate fingerprints, OAuth client configuration, native sign-in, refresh and sign-out |
| iOS | Correct bundle ID, URL scheme/reversed client ID, real client IDs (no placeholders), native sign-in, refresh and sign-out |
| Windows | A supported installed-app OAuth flow, PKCE/state validation, loopback or approved redirect handling, secure token storage |
| Linux | A supported installed-app OAuth flow, PKCE/state validation, redirect handling, secure token storage |
| macOS | Only claim support if the app target, OAuth client, redirect, secure storage, signing and real-device/user testing are complete |

For every claimed platform, test with an ordinary Google account that is neither the OAuth project owner nor a configured test user.

## 5. Google Cloud Console / owner actions

These tasks cannot be completed by committing Flutter source code:

- Confirm the owning Google Cloud project and verified application identity.
- Configure OAuth consent branding, app name, support email, developer contact, authorized domains, privacy policy, and terms URL as applicable.
- Configure the production OAuth audience and publish the consent app.
- Complete Google's verification process for sensitive/restricted scopes when required.
- Configure exact web origins/redirect URIs and native client identifiers.
- Enable only the Google APIs actually used.
- Confirm the final list of scopes and data-retention disclosures.
- Provide real public client IDs to deployment configuration (client IDs are identifiers; never provide client secrets to a public Flutter client).
- Keep any server-side client secret in an appropriate secret store, never in the repository or mobile/web bundle.

Do not invent client IDs or claim these steps have been completed without owner-provided console evidence.

## 6. Security and privacy gates

- Never commit client secrets, refresh tokens, access tokens, service-account keys, or signing credentials.
- Validate OAuth state and use PKCE for installed-app authorization-code flows.
- Request Calendar/Drive/Sheets/Contacts permissions only when needed.
- Provide a clear disconnect/revoke path and describe what local data remains after sign-out.
- Minimize logs and diagnostic data; never log tokens or roster contents.
- Verify cross-account isolation and that a user's roster data is not exposed to another signed-in user.

## 7. Public readiness acceptance

- Consent screen is published for the intended audience.
- Any required Google verification is complete.
- A non-owner, non-tester account can sign in on each platform advertised as supported.
- Optional scopes are requested only when needed and denial does not break basic identity sign-in.
- Refresh/re-consent, sign-out, revoked access, and failure recovery work.
- A real authorized request succeeds for every Google API feature advertised on that platform.
- Privacy and installation documentation matches the actual behavior.

Until all applicable gates pass, status remains **NOT PUBLICLY VERIFIED**. Source tests and fail-closed configuration diagnostics do not replace Google Cloud Console publication, valid platform client IDs/redirects, or sign-in with a normal non-owner account.
