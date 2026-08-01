# Pagination & Async Images

iOS-застосунок, swiftui, мінімальна версія iOS 18.0, Swift 6.0.
Каркас згенеровано з `docs/spec.md`.

## Документація

Уся проектна документація — в `docs/`.
Починай роботу з `docs/README.md`: там індекс і поточний стан.
Якщо в `docs/` є план розробки з кроками — він є єдиним джерелом правди про прогрес.

## Команди

Збірка:

```bash
xcodebuild -project PaginationAndAsyncImages.xcodeproj -scheme PaginationAndAsyncImages -destination 'generic/platform=iOS Simulator' build
```

Тести:

```bash
xcodebuild -project PaginationAndAsyncImages.xcodeproj -scheme PaginationAndAsyncImages -destination 'platform=iOS Simulator,name=iPhone 17' test
```

## Правила роботи

- **Нові файли просто клади в теку `PaginationAndAsyncImages/`.** Таргет підключений як file-system synchronized group (Xcode 16+), тому Xcode підхоплює файли сам — `project.pbxproj` редагувати не треба й не можна.
- **Крок не завершений, поки не проходять збірка і тести.** Не звітуй про готовність раніше.
- **Якщо потрібне рішення, якого немає в `docs/` — зупинись і запитай**, запропонувавши конкретні варіанти. Не вигадуй архітектуру мовчки: прийняте рішення має бути записане в документацію, а не залишитись у чаті.
- `Info.plist` як файлу немає: він генерується збіркою. Нові ключі додаються як `INFOPLIST_KEY_*` у build settings таргета.
- Юніт-тести — Swift Testing (`import Testing`, `@Test`, `#expect`). UI-тести — XCTest.
