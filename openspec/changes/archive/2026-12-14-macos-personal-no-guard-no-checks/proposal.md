# Почему

Находка 65 аудита (тесты macOS):
1. Старая `gate_verdict` (ru/nonru/mixed) осталась в `AppArbiterGate.sh` мёртвым кодом:
   `gate_main` вызывает `gate_verdict_code`. Тесты в `gate-test.sh` проверяли именно
   мёртвую функцию — зелёные тесты скрывали расхождение (находку 02 уже починили, но
   тесты продолжали закреплять старую семантику `nonru`).
2. `install-AppArbiterGate.sh`: если пользователь отказывался от сторожа, обёртка
   личного VPN (Happ/INCY) получала дефолт `country = allow RU`, `onFail = block` —
   личный VPN нельзя запустить за границей и нельзя переопределить. Тест
   `install-test.sh` («сторож: INCY без проверки») закреплял это поведение, хотя имя
   теста обещало «без проверки».

# Что меняется

- `AppArbiterGate.sh`: мёртвая `gate_verdict` удалена.
- `macos/tests/gate-test.sh`: матрица вердиктов проверяет `gate_verdict_code` (её и
  вызывает `gate_main`): `DE DE DE → DE`, `DE PL → mixed` и т. д.; ассерт, что
  `gate_main` использует `gate_verdict_code`, и что `gate_verdict` удалена.
- `install-AppArbiterGate.sh`: личный VPN без сторожа (`W_H_EN != 1`) получает
  `country.enabled = false` — проверок нет вовсе.
- `macos/tests/install-test.sh`: ассерт переименован и ждёт `0|allow|RU|0|…|block`.
- `macos/USER_INSTRUCTIONS.md`: описание поведения без сторожа.

# Риски

- Ранее созданные обёртки личного VPN без сторожа с `country = RU` не переписываются
  автоматически — при переустановке/пересоздании запись получит новое поведение.
