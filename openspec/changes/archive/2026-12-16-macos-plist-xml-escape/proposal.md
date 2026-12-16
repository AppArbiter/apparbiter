# Why

Имя обёртки подставлялось в XML `Info.plist` без экранирования: приложение с `&`
в имени («Tom & Jerry.app») давало невалидный plist (`ExpatError`) — LaunchServices
такой бандл не запустит (находка 57 / M38).

# What Changes

- `macos/install-AppArbiterGate.sh`: `gate_xml_escape` (`&`, `<`, `>`, `"`, `'`);
  `_w_xml` для `CFBundleName`/`CFBundleDisplayName`, `_w_bid_xml` для
  `CFBundleIdentifier`.
- `macos/tests/install-test.sh` 72 → 78: «Tom & Jerry.app» и «A <B> & C.app» —
  сущности в plist, валидность и точные имена через `plistlib`.

# Risks

- Имена без спецсимволов не меняются; имена с сущностями декодируются plist/plutil
  обратно в исходное имя.
