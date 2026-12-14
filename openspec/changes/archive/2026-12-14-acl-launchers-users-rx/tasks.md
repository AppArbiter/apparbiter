# Задачи

- [x] 1.1 `Set-DataAcl` (установщик): правило подпапок `ContainerInherit, ObjectInherit`, `None`
- [x] 1.2 `Update-DataFileAcl` (монитор): то же правило + явный `Users RX` и `Deny` на
      `launchers\Start-WorkApp.ps1` каждый тик
- [x] 1.3 `Protect-RuntimeFiles` защищает лаунчер; `Copy-LauncherRuntime` — Unprotect до,
      Protect после
- [x] 1.4 `tools/acl-test.ps1`: 10 статических проверок (везде) + живая проверка на Windows
- [x] 1.5 `docs.yml` + `docs-test.ps1` (CI: харнесс ACL), `docs/ARCHITECTURE.md`
- [ ] 1.6 Проверка на Windows: после ≥1 мин работы монитора
      `icacls C:\ProgramData\AppArbiter\launchers\Start-WorkApp.ps1` показывает
      `BUILTIN\Users:(I)(RX)` и `(DENY)(W,D)`; ярлык «(проверка VPN)» запускается из-под
      обычного пользователя
