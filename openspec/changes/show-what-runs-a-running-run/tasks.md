## 1. Статус показывает процесс задачи

- [ ] 1.1 Сначала написать `coding-loop/FR-674/S1`, `S2` и `S3` в `packages/lagrange_loop/test/lagrange/loop/status_running_process_test.exs`. Тесты красные, пока строка задачи кончается состоянием и вопросом. Затем добавить `Reap.process/1` и `Reap.unit/1` по D1 и D2, поле `unit` в `Reap.mark/0` и вывод по D3 в `Status.report/2`, `Status.format/3` и `Status.json/2`. Перевести `Watch` на `Reap.unit/1`. Проверить S1-S3 и существующие `watch_reap_test.exs`, `watch_orphan_resume_test.exs` и `status_test.exs`. {after: none} План внесения ошибки: `alive` всегда `true`, тогда S2 падает. Оракул: если копировать проверку, а не вызывать `dead/2`, тест не поймает расхождение, поэтому ревью смотрит, что `process/1` вызывает `dead/2`. {tokens: 20000}

## 2. Проверки

- [ ] 2.1 Запустить `mix precommit` и `openspec validate show-what-runs-a-running-run --strict`. Оба завершаются с кодом 0. {no-behavior: запуск проверок, логики нет}
