# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/)
and this project adheres to the following versioning pattern:

Given a version number MAJOR.MINOR.PATCH, increment:

- MAJOR version when the **API** version is incremented. This may include backwards incompatible changes;
- MINOR version when **breaking changes** are introduced OR **new functionalities** are added in a backwards compatible manner;
- PATCH version when backwards compatible bug **fixes** are implemented.


## [Unreleased]
### Added
- ApiClient user

## [0.7.0] - 2026-12-18
### Changed
- starkbank-ecdsa to v3.0.0

## [0.6.0] - 2026-12-11
### Changed
- signature verification tries the cached Stark public key first, without any request; when it does not match, it fetches up to 10 keys once (limit=10) and tries them in order. Only the first usable key is cached, so a key the API stopped listing keeps being accepted until a verification fails and the list is fetched again. An empty list, or a list with no usable key, clears the cached key.
- `get_public_key_pem` returns the first usable key: on an empty list it raises IndexError instead of NoMethodError, a list without a usable key also clears the cached key, and on refresh it parses up to 10 keys before returning the first

### Fixed
- signature verification skips Stark public keys that cannot be read or belong to another curve, instead of failing; if no listed key matches, it raises InvalidSignatureError
- signature verification raises UnknownError when the public-key response is not JSON or has no list of publicKeys, and keeps the cached key on request errors
- an empty, truncated or malformed signature (including DER whose r and s are not integers) raises InvalidSignatureError without any request
- a signature with extra bytes at the end, an extra element or non-canonical integers is rejected as invalid before any request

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
