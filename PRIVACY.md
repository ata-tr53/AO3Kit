# Privacy & Network Disclosure

`AO3Kit` is an unofficial, open-source client library for Archive of Our Own (AO3). It contains **no analytics, no telemetry, no advertising SDKs, and no third-party tracking**. Its sole dependency (`SwiftSoup`) operates entirely offline to parse HTML.

This document summarizes every external network destination and local storage mechanism used by `AO3Kit` to help app developers complete App Store Privacy Nutrition Labels, Xcode Privacy Reports, and Google Play Data Safety disclosures.

## Network Destinations

| Destination | Purpose | Configurable / Optional? |
| --- | --- | --- |
| `archiveofourown.org` (or selected `AO3Host` mirror) | Primary AO3 web pages, search, downloads, authenticated actions, and AO3-hosted avatars/icons. | Core functionality. Defaults to `archiveofourown.org` (`AO3Host.main`); apps may switch to another official HTTPS mirror (`archiveofourown.com`, `archiveofourown.net`, `archiveofourown.gay`, `archive.transformativeworks.org`) via `AO3Client.init(host:)`, `client.host`, or `try client.setHost(_:)`. |
| `otwstatus.org` | Operational status, uptime history, and incident checks via `client.status` and automatic outage culling. | Disable automatic checks by passing `cullRequestsOnOutage: false` to `AO3Client.init`. |
| Third-party image hosts | Embedded artwork or external icons referenced inside AO3 works or profiles when fetched through `client.images`. | Blocked by default (`restrictImagesToAO3Hosts: true`); pass `restrictImagesToAO3Hosts: false` to `AO3Client.init` to allow non-AO3 image hosts. |

> **Note:** `AO3Client.dissect(url:)` and `AO3Client.isAO3(url:)` also recognize redirect-only (`ao3.org`) and legacy (`insecure.archiveofourown.org`) AO3 domains locally without making network requests. `AO3Client` rejects those non-usable domains as active request hosts (`AO3Host.canBeUsedAsHost == false`).

## Local Storage & Cookies

* **Session Cookies (`HTTPCookieStorage`):** By default, `AO3Session.default` uses `HTTPCookieStorage.shared` so logged-in AO3 sessions persist across app launches (scoped to the active `AO3Host`). Apps requiring isolated or non-persistent sessions can pass `AO3Session.makeEphemeral()` (or a custom `cookieStorage` via `AO3Session.makeDefault(...)`). Switching `client.host` clears cached CSRF tokens and `cachedUsername`; calling `client.account.logout()` or `client.account.logoutFromServer()` clears AO3 session cookies across all `AO3Host.usableHosts`, along with cached CSRF tokens and cached pages.
* **Adult Content Bypass (`bypassAdultBlock`):** Defaults to `false` and automatically removes any existing `view_adult` cookie across all `AO3Host.usableHosts` in the client's `cookieStorage`. Setting `bypassAdultBlock = true` appends `?view_adult=true` per request without writing a cookie; `setAdultBlockBypassCookie(enabled: true)` writes the cookie for the active `AO3Host` only.
* **Response Cache (`AO3Cache`):** Defaults to `.memoryOnly` (nothing written to disk). If configured with `.diskOnly` or `.both`, cached responses are written atomically with file protection (`completeFileProtectionUntilFirstUserAuthentication` on Apple platforms).
* **Image Cache (`AO3ImageStore`):** Defaults to `.both` (memory + disk cache up to 100 MB) with atomic, file-protected writes. Pass `storageStrategy: .memoryOnly` to disable disk caching.

## Apple Privacy Manifest

`AO3Kit` bundles `Sources/AO3Kit/PrivacyInfo.xcprivacy` (automatically aggregated by Xcode's Privacy Report):

* `NSPrivacyTracking`: `false`
* `NSPrivacyTrackingDomains`: empty
* `NSPrivacyCollectedDataTypes`: empty (AO3Kit does not collect or transmit data to its maintainers; apps that store or process AO3 user credentials or reading data should declare their own app-level data handling accordingly)
* `NSPrivacyAccessedAPITypes`: empty (AO3Kit does not call Apple Required Reason APIs)
