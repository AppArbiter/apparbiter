# Почему

Находка 29 аудита (средняя). Схема ACL папки данных была двумя ручными зеркалами:
`Set-DataAcl` / `Protect-RuntimeFiles` в `AppArbiterSetup.ps1` и `Update-DataFileAcl` в
`AppArbiter.ps1`. Списки защищаемых скриптов разошлись: монитор не защищал
`AppArbiterShortcuts.ps1`, `Install-ShortcutBuilder` после копирования не возвращал
`Deny`, а правило подпапок в мониторе потеряло `ObjectInherit` (находка 03 — ярлыки
Gate молча не запускались). Требование «Data folder and ACL» в спеке описывало схему
1.11 (`Users: Modify` на папку) и не отражало ни разделение папка/файлы/подпапки,
ни защиту скриптов.

# Что меняется

- Новый общий файл `AppArbiter.Acl.ps1` (dot-source из монитора и установщика):
  `$ArbRuntimeFiles` (6 файлов, включая `AppArbiter.Acl.ps1` и `AppArbiterShortcuts.ps1`),
  `Get-ArbDataFolderRules` (эталонные правила `Users`: папка RX+создание файлов, файлы
  `Modify (OI)(IO)`, подпапки и файлы в них `RX (CI)(OI)`), `Protect-ArbScripts`
  (Deny записи/удаления для `Users` на все скрипты и лаунчер, идемпотентно),
  `Unprotect-ArbFile`, `Update-ArbLauncherScriptAcl` (RX + Deny лаунчера, находка 03),
  `Test-UsersRule`, `Test-RuleForSid`, `Get-ScriptWriteDenyRights`, `Test-AclRuleSame`.
- `AppArbiterSetup.ps1`: `Set-DataAcl` берёт правила из общего файла;
  `Protect-RuntimeFiles` / `Unprotect-RuntimeFile` — обёртки; `$RuntimeFiles` — из
  общего списка; `Install-ShortcutBuilder` после копирования вызывает
  `Protect-RuntimeFiles` (раньше при составе «только Gate» скрипт оставался с
  наследуемым `Users: Modify`).
- `AppArbiter.ps1`: `Update-DataFileAcl` использует `Get-ArbDataFolderRules`,
  `Protect-ArbScripts`, `Update-ArbLauncherScriptAcl`; локальные копии функций удалены.
- Сборка: `AppArbiter.Acl.ps1` в LAYOUT дистрибутива и в обязательном составе релиза.
- Спека `install-and-startup`: MODIFIED «Data folder and ACL» — полная схема.

# Риски

- Новый файл обязателен рядом с монитором и установщиком; `Copy-RuntimeFiles` бросает
  ошибку, если его нет next to установщика (в дистрибутив входит). Живая проверка
  наследования — только на Windows (`tools/acl-test.ps1`, блок Windows).
