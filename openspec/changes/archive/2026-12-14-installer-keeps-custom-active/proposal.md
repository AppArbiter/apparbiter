# Почему

Находка 08 аудита (высокая). `Build-Config` собирал `activeClients` и `groups[].members`
только из выбора установщика, а выбор строится по каталогу — свои программы
(`customClients`, добавленные в редакторе) переносились как определения, но их id исчезали
из групп и `activeClients`. После `-Action Configure` или повторного Install они молча
переставали наблюдаться.

# Что меняется

- `Build-Config` (`AppArbiterSetup.ps1`): перед формированием групп из `$existing`
  собираются активные свои программы (`activeClients` ∪ `members` групп ∩ id из
  `customClients`), каждая добавляется в свою группу (старая группа → `customClients[].group`
  → `personal`) и попадает в `activeClients` (он — объединение work+personal).
- `$workIds`/`$personalIds` обёрнуты в `@(...)` (скаляр от `& $clean` больше не ломает `+=`).
- `Save-Config`: сообщение показывает «своих программ: N».
- ARCHITECTURE §3.4, USER_INSTRUCTIONS (Configure).

# Тесты

`tools/config-editor-test.ps1` 262 → 270: свой в personal и в work остаётся в своей группе и
`activeClients`; выбор установщика применён; неактивный свой не добавляется; без existing —
как раньше; текст `Save-Config` про своих программ.
