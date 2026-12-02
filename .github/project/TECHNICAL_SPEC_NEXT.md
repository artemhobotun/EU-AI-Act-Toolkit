# Техническое задание: дальнейшее развитие и доработка EU-AI-Act-Toolkit

**Дата составления:** 2026-12-02  
**Целевая ветка:** `main`  
**Статус:** к выполнению

---

## 1. Обновление правил GitHub Linguist (`.gitattributes`)

### Что нужно сделать
Добавить в `.gitattributes` (в секцию `# Structured data layer as project source`) явные правила для перенесённых JS-скриптов и `Dockerfile`:

```gitattributes
.github/tools/scripts/*.js -linguist-documentation -linguist-vendored
.github/tools/docker/Dockerfile -linguist-documentation -linguist-vendored
```

### Для чего
После переноса рабочих скриптов (`build-api.js`, `build-search.js`, `build-versions.js`, `bump-template-version.js`, `check-links.js`, `validate-frontmatter.js`) из `scratch/` в `.github/tools/scripts/` они перестали учитываться в правилах Linguist наравне с `*.sh`. Явное указание гарантирует корректный подсчёт статистики языков в виджете **Languages** на GitHub.

---

## 2. Добавление `Makefile` в корень проекта

### Что нужно сделать
Создать файл `Makefile` в корне репозитория со следующими целями (`targets`):
- `help` (цель по умолчанию) — выводит список доступных команд;
- `validate` — запускает `node .github/tools/scripts/validate-frontmatter.js`, `node .github/tools/scripts/check-links.js`, `bash .github/tools/scripts/check-toolkit-quality.sh` и `npx html-validate --config .github/tools/dev/htmlvalidate.json docs/*.html`;
- `build` — пересобирает индекс поиска (`build-search.js`), публичные API JSON (`build-api.js`), реестр версий (`build-versions.js`) и пакет `starter-pack` (`build-starter-pack.sh`);
- `test` — запускает unit-тесты TypeScript-движка (`.github/tools/quiz-engine`, `npm test`);
- `docker-build` / `docker-run` — собирает образ из `.github/tools/docker/Dockerfile` и запускает локальный контейнер на порту `8080`;
- `all` — последовательно выполняет `validate`, `test` и `build`.

### Для чего
1. Единая точка входа для разработчиков и контрибьюторов: не нужно запоминать длинные пути к скриптам внутри `.github/tools/`.
2. Удобный локальный прогон всех проверок перед пушем в `main`.
3. В блоке **Languages** на GitHub появится язык **Makefile**.

---

## 3. Расширение SQL-слоя (`.github/project/database/queries-and-views.sql`)

### Что нужно сделать
Создать файл `.github/project/database/queries-and-views.sql` в дополнение к существующему `evidence-pack-schema.sql`. Включить в него:
- **SQL Views (представления)** для быстрого аудита:
  - `v_high_risk_systems` — список всех High-Risk систем с владельцем, статусом соответствия и датой последнего пересмотра;
  - `v_overdue_reviews` — системы и поставщики (vendors), у которых просрочена дата периодической проверки;
  - `v_open_incidents` — открытые инциденты, сгруппированные по критичности и статусу эскалации;
- **Аналитические запросы** для подготовки квартального отчёта руководству (`quarterly-ai-review-agenda.md`) и выгрузки Evidence Pack (сводка по категориям риска, статистика обучения персонала по AI literacy, сводка по оценке поставщиков).

### Для чего
1. Делает SQLite-схему из `.github/project/database/` практически применимой для команд, которые ведут учёт локально в БД, а не только в Markdown/CSV.
2. Увеличивает долю осмысленного SQL-кода, благодаря чему **SQL** начнёт отображаться в блоке **Languages** на GitHub.

---

## 4. Скрипт сборки Starter Pack для Windows (`.github/tools/scripts/build-starter-pack.ps1`)

### Что нужно сделать
Написать PowerShell-аналог скрипта `.github/tools/scripts/build-starter-pack.sh`:
- Собирает ZIP-архив `dist/eu-ai-act-starter-pack.zip` средствами `Compress-Archive` с той же структурой каталогов, что и bash-скрипт;
- Проверяет наличие обязательных файлов перед упаковкой;
- Выводит понятное сообщение об успехе/ошибке и размер итогового архива;
- Добавить `.github/tools/scripts/*.ps1 -linguist-documentation -linguist-vendored` в `.gitattributes`.

### Для чего
1. Пользователи на Windows смогут собирать оффлайн-пакет Starter Pack нативно без WSL или Git Bash.
2. В блоке **Languages** на GitHub появится **PowerShell**.

---

## 5. Проверка внешних ссылок в `docs/*.html`

### Что нужно сделать
Расширить шаг проверки ссылок в `.github/workflows/build-and-check.yml` (или доработать `.github/tools/scripts/check-links.js` / `.github/linters/.mlc-config.json`), чтобы проверялись не только внутренние ссылки в `docs/*.html` и внешние ссылки в `toolkit/**/*.md`, но и **внешние ссылки** (`https://...`) на HTML-страницах сайта (`docs/official-sources.html`, `docs/resources.html`, `docs/index.html` и др.).

### Для чего
Позволяет автоматически отлавливать «протухшие» ссылки на документы EUR-Lex, European Commission, AI Office и внешние ресурсы до того, как на них наткнутся пользователи сайта.

---

## 6. Выпуск релиза `v2.1.1`

### Что нужно сделать
1. Актуализировать блок `Unreleased` / `2.1.1` в `.github/project/CHANGELOG.md` и `docs/project/CHANGELOG.md` (описать исправления CI, паритет квиза, добавление SEO-файлов, удаление `scratch/` и обновление GitHub Actions).
2. Запустить workflow **Release Please** вручную (вкладка **Actions → Release Please → Run workflow**) или создать тег и релиз напрямую через GitHub CLI:
   ```bash
   git tag -a v2.1.1 -m "Release v2.1.1"
   git push origin v2.1.1
   gh release create v2.1.1 --title "v2.1.1 — Maintenance, CI & SEO Fixes" --notes "..."
   ```
3. Если использовался `Release Please`, после слияния релизного PR удалить временную ветку `release-please--branches--main`.

### Для чего
Сейчас в сайдбаре GitHub отображается `v2.1.0 — 7 months ago`. Выпуск `v2.1.1` зафиксирует все недавние исправления в истории релизов и обновит дату последнего релиза на актуальную.

---

## Примечание по виджету Contributors на GitHub
- Через GitHub API (`repos/artemhobotun/EU-AI-Act-Toolkit/contributors`) уже отдаётся только `artemhobotun`.
- В самом интерфейсе GitHub боковая панель **Contributors** кешируется на уровне CDN и обновляется с задержкой (от нескольких часов до 24 часов после `git push --force`). Дополнительных действий в репозитории для этого не требуется.
