# Source and dependency notices

The [MIT license](LICENSE) covers the original Pagecraft source, synthetic fixtures and documentation. This repository distributes source only. It includes no third-party libraries, headers, fonts, app icons, wallpapers, screenshots or device data.

The optional USB target dynamically links two separately installed libraries. Their headers carry LGPL-2.1-or-later notices. The following versions identify the local build environment, not required minimums.

| Component | Local version | License and source |
| --- | --- | --- |
| libimobiledevice | 1.4.0 | [LGPL-2.1-or-later](https://github.com/libimobiledevice/libimobiledevice/blob/master/COPYING.LESSER) · [source and contributors](https://github.com/libimobiledevice/libimobiledevice) |
| libplist | 2.8.0 | [LGPL-2.1-or-later](https://github.com/libimobiledevice/libplist/blob/master/COPYING.LESSER) · [source and contributors](https://github.com/libimobiledevice/libplist) |

The local dynamic library chain also uses [libusbmuxd](https://github.com/libimobiledevice/libusbmuxd) 2.1.1 and [libimobiledevice-glue](https://github.com/libimobiledevice/libimobiledevice-glue) 1.3.3 under the LGPL, and [OpenSSL](https://github.com/openssl/openssl) 4.0.3 under [Apache-2.0](https://www.apache.org/licenses/LICENSE-2.0). No command-line utilities from those projects are shipped or invoked. Dependency graphs can differ between installations.

These components retain their own copyrights and licenses. See the [LGPL 2.1 text](https://www.gnu.org/licenses/old-licenses/lgpl-2.1.html) and each installed package's COPYING, COPYING.LESSER or LICENSE files. Before distributing binaries, review the actual linked versions and all applicable notice, license-copy, source and library replacement obligations. This source release does not cover binary redistribution.

SwiftUI, AppKit, Foundation, CryptoKit and system symbols come from Apple's platform. Pagecraft references symbols by name and draws synthetic tiles in code. Device icons, when available, are shown locally in memory and remain the property of their owners. Apple and iPhone are trademarks of Apple Inc. Pagecraft is independent and has no Apple affiliation.
