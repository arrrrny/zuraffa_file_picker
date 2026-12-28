# Workaround: `map-platform-error-missing-substring`

- **Issue**: https://github.com/arrrrny/zuraffa_file_picker/issues/40
- **Date**: 2026-12-27
- **Discovered during**: `/package-example-build` (`EXAMPLE_PLAN.md` `REQ-05: Data Adapters & Error Mapping`)
- **Affected package**: `zuraffa_file_picker@8.0.0-dev.66` (`51e496a`)

## Why (Misfire + Root Cause)

`mapPlatformError()` in `packages/zuraffa_file_picker/lib/src/data/file_picker/platform_failures.dart` (lines 53-55) uses an unguarded substring check:

```dart
if (normalized.contains('unavailable') || normalized.contains('missing')) {
  return AppFailure.unexpected(message: message, code: 'unavailable');
}
```

Passing `FilePickerPlatformFailure(code: 'missing_allowed_extensions', message: 'missing')` returns `UnexpectedFailure(code: 'unavailable')` instead of preserving the vendor error code `'missing_allowed_extensions'`.

## What (Workaround Sites)

- `packages/zuraffa_file_picker/example/test/example_verification_test.dart` (`REQ-05` test): asserts the current buggy `'unavailable'` return code with an inline `WORKAROUND(map-platform-error-missing-substring)` comment and logs `[WORKAROUND arrrrny/zuraffa_file_picker#40] REQ-05: ...`.
- `packages/zuraffa_file_picker/example/README.md`: lists issue `#40` under **Known Gaps & Workarounds**.
- `EXAMPLE_PLAN.md`: marks `REQ-05` as `WORKAROUND(#40)` and logs the row in Section 6.

No files under `lib/`, `bin/`, or package `test/` were modified.

## Proper Implementation Plan

Narrow the `missing` branch in `packages/zuraffa_file_picker/lib/src/data/file_picker/platform_failures.dart` so it matches missing-plugin / unavailable errors (e.g. `missing_plugin` / `missingplugin` / `unavailable`) without swallowing unrelated vendor codes like `missing_allowed_extensions`, and add regression tests in `packages/zuraffa_file_picker/test/data/file_picker/platform_failures_test.dart`.

## Exit Criteria

- `arrrrny/zuraffa_file_picker#40` is closed with a merged fix.
- `mapPlatformError(const FilePickerPlatformFailure(code: 'missing_allowed_extensions', message: 'missing')).code` returns `'missing_allowed_extensions'`.
- Revert this workaround with `/skill:workaround-whole map-platform-error-missing-substring` and update `REQ-05` in `EXAMPLE_PLAN.md` to `PASS`.
