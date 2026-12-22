# Changelog

All notable changes to AESDumpster are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/2.0.0/).

## [Unreleased]

## [v1.4.0] - 2026-12-22

First release of the cross-platform fork: AESDumpster now builds and runs
on Linux, and file problems are reported instead of failing silently.

### Added

- Linux support: a static `aesdumpster` binary that scans Windows PE
  executables exactly like the Windows build, built with `make`.
- `--help` and `--version` options.
- Inputs without a known size: pipes, process substitution and `/dev/stdin`
  are read until end of input.
- MIT license file; the fork's modifications are MIT licensed.

### Changed

- A file that cannot be opened or read is reported on stderr with the
  reason, the remaining files are still scanned, and the exit status is 1
  when any file failed. Previously the tool stopped at the first bad file
  without a message and always exited 0.
- Executables are memory-mapped instead of copied into memory, so scanning
  a large executable no longer doubles the memory it holds.
- Launching without arguments on Linux prints usage and exits instead of
  waiting for input.

### Fixed

- Each scanned file is closed after reading, so scanning many files in one
  run no longer fails partway through on the file descriptor limit.
- A short read — an I/O error or a file truncated while reading — is
  reported as an error instead of scanning uninitialized memory.
- The pattern scanner no longer reads one byte past its pattern string
  after a match.

[Unreleased]: https://github.com/nradchenko/AESDumpster/compare/v1.4.0...HEAD
[v1.4.0]: https://github.com/nradchenko/AESDumpster/releases/tag/v1.4.0
