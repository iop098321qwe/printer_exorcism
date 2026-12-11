# Changelog

All notable changes to this project will be documented in this file. See [commit-and-tag-version](https://github.com/absolute-version/commit-and-tag-version) for commit guidelines.

## [0.1.1](https://github.com/iop098321qwe/printer_exorcism/compare/v0.1.0...v0.1.1) (2026-12-11)

### Bug Fixes

* **discovery:** finalize registry handles before unloading hives ([90eb920](https://github.com/iop098321qwe/printer_exorcism/commit/90eb92067fe78a782f9f2e6fdf1abcd3909b7a80))
* **discovery:** honor target profiles and JSON reporting ([d879b05](https://github.com/iop098321qwe/printer_exorcism/commit/d879b050ea1294e1b536ea759b78dc025e07f886))
* **discovery:** release registry keys before unloading profiles ([8216ec8](https://github.com/iop098321qwe/printer_exorcism/commit/8216ec831b57034e185bdfb2ce7eda3c3413a3b0))

### Documentation

* **discovery:** show how to report on another Windows profile ([005daa4](https://github.com/iop098321qwe/printer_exorcism/commit/005daa40e497965a6a0e6a45ccf7d5c3a487e4d1))

## [0.1.0](https://github.com/iop098321qwe/printer_exorcism/compare/v0.0.3...v0.1.0) (2026-12-11)

### ⚠ BREAKING CHANGES

* **commands:** Replace Make-PrintersSuffer with Start-PrinterCleanup in
  scripts and automation. The same arguments remain supported.

### Bug Fixes

* **installer:** restore PowerShell module name checks ([e064f91](https://github.com/iop098321qwe/printer_exorcism/commit/e064f91c554f48a327763a9b2885f038a309ac25))

### Documentation

* **commands:** clarify the cleanup wrapper defaults ([61e22ac](https://github.com/iop098321qwe/printer_exorcism/commit/61e22aceefd9042952f20a24e3b7ba6ed6f188e4))
* **help:** clarify printer cleanup options and defaults ([ee13788](https://github.com/iop098321qwe/printer_exorcism/commit/ee137886f887465f5c3f5c5e85c3734bf5d344a8))

### Refactor

* **commands:** rename Make-PrintersSuffer to Start-PrinterCleanup ([3ef7c5a](https://github.com/iop098321qwe/printer_exorcism/commit/3ef7c5aff258e34111ecf085da0992721e07bc0d))

## [0.0.3](https://github.com/iop098321qwe/printer_exorcism/compare/v0.0.2...v0.0.3) (2026-12-02)

### Documentation

* **agents:** explain which changes appear in release notes ([dd4d12c](https://github.com/iop098321qwe/printer_exorcism/commit/dd4d12c38e557beb9dd95d002eb85321b8df7295))
* **agents:** point contributors to the new user guide pages ([57e25b7](https://github.com/iop098321qwe/printer_exorcism/commit/57e25b76bfa82b635dc6c69d511367ad4c379941))
* **agents:** write commit subjects for release notes ([e09593c](https://github.com/iop098321qwe/printer_exorcism/commit/e09593c30c8c021751925c2d31b39883ec5cd582))
* **commands:** show full automated cleanup as the first example ([ca3965d](https://github.com/iop098321qwe/printer_exorcism/commit/ca3965d3d962caf6d768868cd66f12cc1818478e))
* guide users through installation, discovery, and cleanup ([8a67fc8](https://github.com/iop098321qwe/printer_exorcism/commit/8a67fc86bdccfde423f117bf2c7a35b3a43036d2))
* **workflows:** show how to run and verify a full printer reset ([4f45007](https://github.com/iop098321qwe/printer_exorcism/commit/4f45007f2a1283d083f761fba279ee57766e1507))

## [0.0.2](https://github.com/iop098321qwe/printer_exorcism/compare/v0.0.1...v0.0.2) (2026-12-02)

### Bug Fixes

* **installer:** explain when stable release lookup fails ([dbec754](https://github.com/iop098321qwe/printer_exorcism/commit/dbec754c60bfca7912a43b73cb8036983b17c1cd))

## 0.0.1 (2026-12-01)

### Features

* **cleanup:** compare printer mappings against group policy ([8cb34ef](https://github.com/iop098321qwe/printer-exorcism/commit/8cb34efd3e79eea33e4674418a98b51894c73906))
* **cleanup:** remove current-user printer mappings ([514b1e1](https://github.com/iop098321qwe/printer-exorcism/commit/514b1e1a293d0a4ffd539657e1b7c8d23d4afd74))
* **cleanup:** remove stale printer connections and devices ([a94c779](https://github.com/iop098321qwe/printer-exorcism/commit/a94c7790d067448013661900c6d84ed3a81803b2))
* **cleanup:** retry failed operations with elevation ([5ae146a](https://github.com/iop098321qwe/printer-exorcism/commit/5ae146a1b8b6e2591e4820a8497e88a718596d14))
* **cleanup:** support unattended and system-wide runs ([d6154a1](https://github.com/iop098321qwe/printer-exorcism/commit/d6154a1cb64e0666638d2c14289bcfd3955b132b))
* **cleanup:** target another user's printer mappings ([071f251](https://github.com/iop098321qwe/printer-exorcism/commit/071f251e0dd437078d7626d994e5b1b235fbb3be))
* **discovery:** add target-user and JSON options ([097be98](https://github.com/iop098321qwe/printer-exorcism/commit/097be98aa5407f9a83cab1488b63ee0f4038f6d3))
* **discovery:** inventory printers for the current user ([bb46835](https://github.com/iop098321qwe/printer-exorcism/commit/bb468357ee285ebc948d23d2e6d0b68be76f9e95))
* **installer:** install the module for one or all users ([88a49e1](https://github.com/iop098321qwe/printer-exorcism/commit/88a49e15313a4ed73725fcf1e717e6a231ad5d97))
