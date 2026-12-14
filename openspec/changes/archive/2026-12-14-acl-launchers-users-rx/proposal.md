# Почему

Находка 03 аудита (критично). Эталонное правило папки данных для подпапок —
`ReadAndExecute` с `ContainerInherit` + `InheritOnly` — не имело `ObjectInherit`.
Файлы внутри `launchers\` (в частности `Start-WorkApp.ps1`, на который ссылаются все
ярлыки «(проверка VPN)») не наследовали `Users: RX` ни от него, ни от `ProgramData`
после того как монитор на первом тике отключил наследование
(`SetAccessRuleProtection($true, $true)`) и снял все `Users`-Allow. Итог: после первого
тика монитора запуск любого ярлыка Gate от обычного пользователя падал с
`Access denied` при скрытом окне — «клик и ничего»; сразу после установки работало за
счёт наследуемого `C:\ProgramData → Users (OI)(CI)(RX)`. `Set-DataAcl` (установщик) и
`Update-DataFileAcl` (монитор) — ручные зеркала, ошибка была в обоих.

# Что меняется

- Оба зеркала: правило подпапок — `ReadAndExecute`, `'ContainerInherit, ObjectInherit'`,
  `'None'` (без `InheritOnly`) — файлы в `launchers\` и папка `launchers` наследуют
  `Users: RX`; `Modify` на файлы данных остаётся только в корне (`(OI)(IO)(M)`).
- `Update-DataFileAcl` каждый тик проверяет `launchers\Start-WorkApp.ps1`: `Users RX`
  (Allow) и `Deny` записи/удаления — чинит оба ACE (самолечение после обновления с
  1.20.22: переписывание папки распространяет наследование на файлы).
- Установщик: `Protect-RuntimeFiles` защищает лаунчер в `launchers\` (Deny записи);
  `Copy-LauncherRuntime` снимает запрет перед перезаписью (`Unprotect-RuntimeFile`) и
  вызывает `Protect-RuntimeFiles` после.
- Новый харнесс `tools/acl-test.ps1`: статические проверки обоих зеркал (идут везде) и
  живая проверка `Update-DataFileAcl` через `Get-Acl` на Windows (на Linux пропуск);
  подключён в CI (`docs.yml`) и `docs-test.ps1`.

# Риски

- Живая часть `acl-test.ps1` исполняется только на Windows — в CI Ubuntu проверяется
  статика; на Windows-машине пользователя нужно прогнать `pwsh tools/acl-test.ps1`.
- Самолечение при обновлении: папка переписывается на первом тике (обычно), файл
  чинится явным ACE; существующие 1.20.22-установки восстановятся без переустановки.
