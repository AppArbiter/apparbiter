## ADDED Requirements

### Requirement: macOS Info.plist XML escaping

Установщик macOS (`install-AppArbiterGate.sh`) SHALL экранировать текстовые значения (`&`, `<`, `>`, `"`, `'`) через `gate_xml_escape` перед подстановкой в XML `Info.plist`, чтобы имена приложений с `&` или `<` давали валидный plist, а `CFBundleName`/`CFBundleDisplayName` после разбора совпадали с исходным именем обёртки.

#### Scenario: Ampersand in app name

- **WHEN** устанавливается `Tom & Jerry.app`
- **THEN** в Info.plist записано `Tom &amp; Jerry`, plist валиден, CFBundleName равен «AppArbiter Gate — Tom & Jerry»

#### Scenario: Angle brackets in app name

- **WHEN** устанавливается `A <B> & C.app`
- **THEN** `&lt;`/`&gt;`/`&amp;` экранированы, plist валиден, имя декодируется обратно
