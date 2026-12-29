# Changelog

## 0.1.1

- Lower the `http` dependency floor to 1.2.2 so the declared Dart 3.3 minimum is resolvable.
- Preserve `package:http` connection and redirect flags when forwarding unmatched requests.
- Deep-freeze nested query matcher values.
- Expand onboarding examples and integration coverage.

## 0.1.0

- Add named scenarios, route matching, response builders, delays and simulated failures.
- Add explicit unmatched-request policies and a release-mode guard.
- Add Dio and package:http integrations, fixture loader, and optional Flutter debug panel.
