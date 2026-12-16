# Security

Please report vulnerabilities privately through
[GitHub security advisories](../../security/advisories/new), not in public issues.

## Design

- Web content runs in WebKit's own sandboxed processes. Engine fixes arrive with macOS updates.
- The app runs with App Sandbox and Hardened Runtime.
- Feature scripts run in isolated content worlds, never in the page's own JavaScript world.
- No telemetry. The app only connects to the sites you open and, when enabled, update and filter-list feeds.
