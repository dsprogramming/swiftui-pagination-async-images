# Pagination & Async Images

Проект згенеровано зі специфікації `PaginationAndAsyncImages.md`.

| Параметр | Значення |
| --- | --- |
| Bundle ID | `com.dsprogramming.paginationandasyncimages` |
| UI-фреймворк | swiftui |
| Мінімальна iOS | 18.0 |
| Swift | 6.0 |

## Як запустити

```bash
open PaginationAndAsyncImages.xcodeproj
```

Або зі збірки в терміналі:

```bash
xcodebuild -scheme PaginationAndAsyncImages -destination 'platform=iOS Simulator,name=iPhone 17' build
```

## Тести

```bash
xcodebuild -scheme PaginationAndAsyncImages -destination 'platform=iOS Simulator,name=iPhone 17' test
```

## Додавання файлів

Таргети підключені як file-system synchronized groups (Xcode 16+).
Достатньо покласти новий `.swift` у теку `PaginationAndAsyncImages/` — Xcode підхопить його сам, редагувати `.xcodeproj` не треба.
