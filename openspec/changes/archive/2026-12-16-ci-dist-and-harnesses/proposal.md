# Why

`docs.yml` не запускал `build-dist.py`: битые относительные ссылки в dist,
пропавший файл LAYOUT/MACOS_LAYOUT и кривые пути `agent-manifest.json`
обнаруживались только на push тега, когда `release.yml` падал и релиз не выходил.
`gate-test.ps1`, `config-editor-test.ps1`, `service-policy-test.ps1` не вызывались
ни одним workflow; `gate-test.ps1` использовал `$env:TEMP` (на ubuntu пуст);
actions не запинены по SHA, PSScriptAnalyzer не зафиксирован; сбои smoke/linux в
`macos.yml` не давали аннотаций (находка 64 / I1, I2, I7).

# What Changes

- `tools/build-dist.py`: `localize_manifest` приводит `docs` из
  `agent-manifest.json` к раскладке каждого архива (лишние для платформы ключи
  убираются), чтобы пути в манифесте внутри архива существовали.
- `tools/build-dist-test.py` 20 → 29: реальная сборка Windows+macOS, `broken links:
  NONE`, `.ps1 без BOM: NONE`, `.sh без +x: NONE`, состав архивов по LAYOUT/
  MACOS_LAYOUT, пути `docs` манифеста внутри zip/tar.
- `docs.yml`: сборка dist-шага (вне репозитория, `$RUNNER_TEMP`) с проверкой
  `broken links: NONE`; шаги `gate-test`, `config-editor-test`,
  `service-policy-test`, `monitor-guard-test`; actions по SHA; PSScriptAnalyzer
  `-RequiredVersion 1.25.0`.
- `macos.yml`: `::error::`-аннотации для smoke и linux-джобы; actions по SHA.
  `release.yml`: actions по SHA.
- `tools/gate-test.ps1`: `[System.IO.Path]::GetTempPath()` вместо `$env:TEMP`.

# Risks

- В архивах `agent-manifest.json` теперь описывает только документы, входящие в
  этот архив, с путями от его корня; в репозитории манифест не меняется.
