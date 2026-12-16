# Why

`AppArbiterGate.sh`, `set-AppArbiterGateCheck.sh` понимают `APPARBITER_CONF`, а
установщик (и фактически удаление) брали только `$G_DATA_DIR/launchers.conf`:
харнесс/агент с `APPARBITER_CONF` получал конфиг в другом месте (находка 63 / M44).

# What Changes

- `macos/install-AppArbiterGate.sh`: `G_CONF="${APPARBITER_CONF:-$G_DATA_DIR/launchers.conf}"`;
  каталог для `G_CONF` создаётся вместе с `G_DATA_DIR`.
- `macos/uninstall-AppArbiterGate.sh`: тот же `G_CONF` с `APPARBITER_CONF`.
- `macos/tests/install-test.sh` 94 → 99: установка с `APPARBITER_CONF` пишет
  запись в указанный файл; удаление с `APPARBITER_CONF` удаляет указанный файл,
  не трогая основной; `docs-test` 269 → 270.

# Risks

- Без переменной поведение прежнее.
