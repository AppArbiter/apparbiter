## ADDED Requirements

### Requirement: CI validates distribution and Windows harnesses

CI `docs.yml` SHALL запускать `gate-test.ps1`, `config-editor-test.ps1`, `service-policy-test.ps1`, `monitor-guard-test.ps1`, собирать `tools/build-dist.py` для Windows и macOS и проверять `broken links: NONE`, состав архивов по LAYOUT/MACOS_LAYOUT и существование путей `docs` из `agent-manifest.json` внутри архивов. Версии actions SHALL быть зафиксированы по SHA, PSScriptAnalyzer — по `RequiredVersion`; сбои `macos.yml` SHALL давать `::error::`-аннотации.

#### Scenario: Windows harnesses run on push and PR

- **WHEN** выполняется `docs.yml` на push/PR
- **THEN** запускаются gate-test, config-editor-test, service-policy-test, monitor-guard-test

#### Scenario: Distribution built and validated in CI

- **WHEN** выполняется `docs.yml`
- **THEN** `build-dist.py` собирает Windows и macOS вне репозитория, проверяются `broken links: NONE`, состав по LAYOUT/MACOS_LAYOUT и пути `docs` манифеста внутри архивов

#### Scenario: Actions pinned and analyzer version fixed

- **WHEN** читаются workflow
- **THEN** actions используют SHA коммитов, Install-Module PSScriptAnalyzer содержит -RequiredVersion

#### Scenario: macOS job failures annotated

- **WHEN** smoke или linux-джоба `macos.yml` падает
- **THEN** в логе есть `::error::`-аннотации
