# Tasks

- [x] 1.1 `check_out_path`: опасные пути (корень, home/предки, repo/пересечение, mount)
- [x] 1.2 Маркер `.apparbiter-dist`; без маркера — отказ, `--force` явно
- [x] 1.3 Атомарная сборка через временный соседний каталог для `--out` и `--macos-out`
- [x] 1.4 `tools/build-dist-test.py` (20 проверок) и шаг CI в docs.yml
- [x] 1.5 OpenSpec ADDED «Distribution builder refuses dangerous output paths»
- [ ] 1.6 Живая проверка: `--out .` и `--out <чужой каталог>` отказывают, обычная сборка 1.20.67 проходит
