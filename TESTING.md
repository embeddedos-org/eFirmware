# Testing

## Running

```sh
cmake -S . -B build -DCMAKE_BUILD_TYPE=Debug -DEFW_SANITIZE=ON
cmake --build build --parallel
ctest --test-dir build --output-on-failure --no-tests=error
```

`--no-tests=error` makes an empty test set fail: without it `ctest` exits 0
when it finds no tests at all, which looks the same as a passing suite.

Tests are on by default for host builds. They switch off only when
cross-compiling, where there is no machine to run them on.

## Suites

| ctest name | File | Covers |
|---|---|---|
| `efw_sha256` | `tests/test_sha256.c` | 4 NIST vectors; one-byte-at-a-time equivalence; 55/56/63/64-byte padding boundaries; 10^6-byte length carry; constant-time comparison; zero-length `update()` |
| `efw_crc32` | `tests/test_crc32.c` | Published check values; chunk-boundary independence at all 10 split points; NULL/zero handling; single-bit sensitivity |
| `efw_image` | `tests/test_image.c` | Build; serialise/parse round trip; documented byte offsets; every single-bit payload flip (128 cases); length mismatch; bad magic; unknown header version; wrong header size; oversized and boundary `sig_len`; signature attach, padding and round trip; status strings |
| `efw_abi` | `tests/test_abi.c` | The wire format: `offsetof` of every header field, total size, field widths, the shared magic, header version and `efw_sig_type_t` values, and the serialised bytes (little-endian magic, zero `reserved`) |
| `efw_cross_build_defaults` | `tests/cross_defaults.cmake` | A nested cross configure (`CMAKE_SYSTEM_NAME=Generic`) with default options leaves `EFW_BUILD_TOOLS` and `EFW_BUILD_TESTS` off. Not registered under Visual Studio or Xcode |
| `efw_example_esp32s3` | `tests/test_example_esp32s3.c` | `examples/esp32s3/verify_esp32s3.c` built on the host against ESP-IDF stand-ins (`tests/esp_idf_stub/`): an intact image verifies; a tampered payload, erased flash and an `image_size` of `0xFFFFFFFF` are refused; the flash mapping is released with the handle `spi_flash_mmap()` returned on every path |
| `efw_example_stm32f4` | `tests/test_example_stm32f4.c` | `examples/stm32f4/verify_stm32f4.c` with its flash pointed at a test-owned buffer: an intact image verifies; a tampered payload, erased flash, an `image_size` of `0xFFFFFFFF` and one byte past the slot are refused; the 32-bit wrap of the old bounds check is reproduced in `uint32_t` |
| `efwtool_pack_accepts_valid_args` | `tests/efwtool_cli.cmake` | `pack` with valid `--load`/`--entry`/`--flags`/`--version` exits 0, prints `packed` and writes the image |
| `efwtool_pack_rejects_*` | `tests/efwtool_cli.cmake` | Each bad option argument listed in `tests/CMakeLists.txt` exits 2, names the option on stderr and writes no image. The `*_missing_value` cases give an option last, without its value |
| `efwtool_max_size_payload_round_trip` | `tests/efwtool_max_size.cmake` | A 64 MiB payload, the largest `pack` accepts, packs, and the image passes `inspect` and `verify` |
| `efwtool_pack_reports_write_failure` | `tests/efwtool_write_failure.cmake` | With `ulimit -f 0`, `pack` exits 1 with `cannot write <output>`, for an image that fails on the first write and for one that only fails on `fclose()`. Not registered on Windows, which has no `ulimit` |

## The rule that matters

**A test that cannot fail is not a test.** Before a change lands, break the
implementation on purpose and confirm a test catches it.

This suite has been checked that way. Corrupting one SHA-256 round constant
(`0x428a2f98` → `0x428a2f99`) and short-circuiting the digest comparison in
`efw_image_verify()`, re-run on 2026-12-31 against the 24-test suite,
produced:

```
83% tests passed, 4 tests failed out of 24

The following tests FAILED:
	  1 - efw_sha256 (Failed)
	  3 - efw_image (Failed)
	  6 - efw_example_esp32s3 (Failed)
	  7 - efw_example_stm32f4 (Failed)
```

The `efwtool` checks and `efw_cross_build_defaults` pass against that sabotage,
as expected: the latter only configures a build, and `pack` and
`verify` agree with each other however SHA-256 is computed. The CI round trip
is what compares `efwtool`'s digest with an independent `sha256sum`.

Re-run that check whenever the suite grows. A suite that stays green against a
sabotaged implementation is reporting safety that does not exist.

## Independent cross-check

`efw_sha256` is validated against published NIST vectors in the unit tests and,
in CI, against the platform `sha256sum` over a 64 KiB random payload. Agreeing
with a second implementation catches whole classes of error that self-consistent
tests cannot.

## Test matrix status

| # | Category | State | Note |
|---|---|---|---|
| 1 | Unit | **PASS** | 4 unit-test programs, `ctest` green |
| 2 | Integration | **PASS** | `efwtool` exercises the library end to end, in ctest and in CI |
| 3 | Functional | **PASS** | pack / inspect / verify against real files |
| 4 | End-to-end | **PASS** | CI round-trip job, including tamper rejection |
| 5 | Acceptance | **PARTIAL** | Each implemented component in the README's "What is implemented" table has the covering test it lists; the README's statements about what eBoot accepts were checked by reading eBoot's source, and no test here runs eBoot |
| 6 | Security | **PARTIAL** | Malformed-header and constant-time paths tested; no signature verification exists to test |
| 7 | Performance | **NOT RUN** | No budget declared; image verification is not on a hot path |
| 8 | Smoke | **PASS** | `efwtool verify` on a packed image |
| 9 | Regression | **PASS** | Full suite re-run on every change |
| 10 | UI / UX | **NOT RUN** | No user interface in this repository |

Coverage is not yet measured, so no coverage figure is published.
