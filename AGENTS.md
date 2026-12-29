# Lab ID — instructions for Codex

29.12.2026: owner authorized private VFPixDev/Lab-ID and GitHub Actions builds. Native iOS via xtool and universal Android via Kotlin/Gradle. For an enrolled user prioritize fresh QR immediately after biometric unlock. No extra tap, no fake success. Previous PWA instructions are historical.

16.10.2026: current source/release candidate is standalone native iOS 1.2.4 build 12; see ios/RELEASE-1.2.4.md. Replaces the fixed 25-second QR background watchdog with the real challenge deadline and iOS expiration; separate initial ID setup; request/page-bound native consent before delete-profile, including bridge abort/cancel guards. Local tests/arm64 checks passed; physical iPhone 1.2.4 E2E remains unverified. Do not recreate the retired server.

Owner update, 15.10.2026: the current delivery is the standalone native iOS client in `ios/`, version 1.1.1 source candidate (see ios/RELEASE-1.1.1.md; new native card/auto-reply physical E2E unverified), with selectable UIKit photo/QR and original MAX ID inside WKWebView and real LocalAuthentication/Keychain. The owner confirmed the photo flow works in 0.5 and authorized decommissioning the old production app. Do not recreate the PWA server unless explicitly requested. Preserve shared certificates/other sites. Compile via xtool locally or on GitHub Actions, never on production. The original PWA requirements below describe the historical target; see `ios/RELEASE-1.0.md` and `ios/SECURITY-1.0.md` for the current release.

Read `START_HERE_CODEX.md`, `docs/RESEARCH.md`, `docs/REQUIREMENTS.md`, `docs/VALIDATION.md` before changing the architecture. Communicate with the owner in Russian, briefly, and act on authorized reversible work without repeated confirmations.

The owner's destination is a real Safari PWA for their own MAX digital ID, with phone/OTP/2FA login, original ID UI, persistent login/device binding and a Docker container without nginx. The device name must be exactly `Lab ID`. Develop from the standalone root; `prototype/` is a historical reference, not the deployment target.

Never equate opcode-105 acceptance or a new WebAppData launch with successful ESIA linking. Inspect the returned startParam and signed initData start_param. The owner-confirmed mismatched-number test gives `ERROR_PHONE_MISMATCH` there. HTTP 200 with status `failed` is failure. Never fabricate server codes, identity data, QR validity, biometric success, security status, or native capabilities.

Log all relevant processing events with correlation and timings; redact credentials and document values by construction. Do not log raw request URLs containing codes, signed data URLs or WebAppData. Do not import the owner's old ESIA callback or use it again. Do not request passwords/tokens in chat; enter them only in the local UI. Do not auto-delete or migrate an existing ID profile while debugging. The original official create flow may delete a profile on the explicit user action; preserve original intent and document effects before modifying that behavior.

Preserve server-side stored session tokens and device identifiers across restarts. A transient network failure must not erase a valid saved login. A revoked session should expose a clear retry/new-login path, without endless redirects. Token storage and logs are separate. Keep same-origin protection, fixed upstream allowlists and encrypted persistent records. No proxying of ESIA login pages or interception of Gosuslugi credentials.

Automatic return from a registered `max.ru` callback is unresolved. A PWA cannot claim that domain. Do not relabel a paste-link fallback as automatic return. Actual WebAuthn must verify the cryptographic assertion server-side and support user verification; a client-side success boolean is not authentication. Preserve honest unavailable capability responses until implemented.

Run `npm ci`, `npm test`, `npm run check`, then `docker compose config` when available. Do not start the retired server. Use the user's browser/iPhone for authenticated end-to-end checks only with authorized UI interactions. Do not send test SMS or mutate identity profiles through unattended tests. Tests must use synthetic credentials. Record exactly which end-to-end scenarios were checked and which remain unverified.

Do not put nginx in this container. Default publication is `127.0.0.1:8787`. Public HTTPS ingress, if needed for iPhone, must be separately configured and must preserve the declared origin. Do not expose unauthenticated debug endpoints or a credential vault to the Internet.
