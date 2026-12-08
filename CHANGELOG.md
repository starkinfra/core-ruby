# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/)
and this project adheres to the following versioning pattern:

Given a version number MAJOR.MINOR.PATCH, increment:

- MAJOR version when the **API** version is incremented. This may include backwards incompatible changes;
- MINOR version when **breaking changes** are introduced OR **new functionalities** are added in a backwards compatible manner;
- PATCH version when backwards compatible bug **fixes** are implemented.


## [Unreleased]
### Changed
- signature verification tries the cached newest Stark public key, then fetches up to 10 keys once and tries each of them. Only the newest key is cached, so a key the API no longer lists is rejected.

## [0.5.0] - 2026-11-24
### Added
- patch_multi method, the PATCH counterpart of post, to update several resources in one request

## [0.4.0] - 2026-10-15
### Added
- plural of resource names ending in "ch", "sh" or "x", which now take "es" (speech becomes speeches)

## [0.3.0] - 2025-02-19
### Added
- post_sub_resource method

## [0.2.2] - 2023-07-20
### Fixed
- request object return

## [0.2.1] - 2023-07-20
### Fixed
- request query parameter

## [0.2.0] - 2023-07-19
### Added
- raw methods

## [0.1.0] - 2023-05-04
### Added
- post_raw method

## [0.0.1] - 2023-01-04
### Added
- starkcore API basic functionalities for starkbank and starkinfra 
