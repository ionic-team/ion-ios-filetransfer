# [2.1.0](https://github.com/ionic-team/ion-ios-filetransfer/compare/2.0.0...2.1.0) (2026-12-22)


### Features

* send the web view's cookies with transfers when a web view is passed ([#28](https://github.com/ionic-team/ion-ios-filetransfer/issues/28)) ([0a26c5f](https://github.com/ionic-team/ion-ios-filetransfer/commit/0a26c5f6b5d860f957df3bf97c9efc1b5ed9d52f))

# [2.0.0](https://github.com/ionic-team/ion-ios-filetransfer/compare/1.0.3...2.0.0) (2026-09-16)


### Features

* bump minimum deployment target to iOS 15 ([#25](https://github.com/ionic-team/ion-ios-filetransfer/issues/25)) ([b7f74e8](https://github.com/ionic-team/ion-ios-filetransfer/commit/b7f74e8bb188f11eadae9b2fc75800aea475d81b))


### BREAKING CHANGES

* the minimum supported iOS version is now 15.0. Apps
with a deployment target of iOS 14 can no longer consume this library.

## [1.0.3](https://github.com/ionic-team/ion-ios-filetransfer/compare/1.0.2...1.0.3) (2026-03-09)


### Bug Fixes

* Build with Xcode 16 ([#20](https://github.com/ionic-team/ion-ios-filetransfer/issues/20)) ([99fd12d](https://github.com/ionic-team/ion-ios-filetransfer/commit/99fd12d536e03c3b48c36281d05db3862b51ecc0))

## [1.0.2](https://github.com/ionic-team/ion-ios-filetransfer/compare/1.0.1...1.0.2) (2026-02-03)


### Bug Fixes

* correct semantic-release plugin execution order to prevent GitHub release timing issue ([#17](https://github.com/ionic-team/ion-ios-filetransfer/issues/17)) ([2cc0dbc](https://github.com/ionic-team/ion-ios-filetransfer/commit/2cc0dbcb05b06595e9e86b322569891cd2ecdc00))
* Return response body in HTTP Error ([#13](https://github.com/ionic-team/ion-ios-filetransfer/issues/13)) ([0302920](https://github.com/ionic-team/ion-ios-filetransfer/commit/0302920c122b98af348e4fa8cdf62342d5ceac50))
* use absolute paths for debug symbols in XCFramework creation ([#15](https://github.com/ionic-team/ion-ios-filetransfer/issues/15)) ([1f69029](https://github.com/ionic-team/ion-ios-filetransfer/commit/1f69029fa6546ded361566de6b7c5170f9b2664c))

## 1.0.1

### 2025-08-01

- Fix progress notification for `uploadFile`.
- Fix error (only visible in logs) related to `chunkedMode` and `httpBodyStream`.

## 1.0.0

### 2025-04-14

- Implement native library with methods `downloadFile` and `uploadFile`.
