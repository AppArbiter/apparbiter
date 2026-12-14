# Задачи

- [x] 1.1 `AppArbiter.Acl.ps1`: `$ArbRuntimeFiles` (6 файлов + лаунчер), `Get-ArbDataFolderRules`,
      `Protect-ArbScripts`, `Unprotect-ArbFile`, `Update-ArbLauncherScriptAcl`, помощники
- [x] 1.2 `AppArbiter.ps1`: dot-source, `Update-DataFileAcl` на общих функциях, локальные копии удалены
- [x] 1.3 `AppArbiterSetup.ps1`: dot-source, `$RuntimeFiles` из общего списка, `Set-DataAcl` на
      `Get-ArbDataFolderRules`, обёртки `Protect-RuntimeFiles`/`Unprotect-RuntimeFile`,
      `Install-ShortcutBuilder` защищает скрипт после копирования
- [x] 1.4 `tools/acl-test.ps1`: статика + разбор эталонных правил на Linux + живая часть на Windows
- [x] 1.5 Сборка: LAYOUT `tools/build-dist.py`, обязательный состав `release.yml`
- [x] 1.6 Спека `install-and-startup` MODIFIED «Data folder and ACL»; ARCHITECTURE, USER_INSTRUCTIONS,
      AGENT-GUIDE, README
- [ ] 1.7 Живая проверка на Windows: после установки `icacls C:\ProgramData\AppArbiter\AppArbiterShortcuts.ps1`
      показывает `BUILTIN\Users:(DENY)(W,D,...)`; состав «только Gate + конструктор» — тот же Deny;
      в `monitor.log` нет повторяющихся строк `acl:` на каждом тике
