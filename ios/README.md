# Lab ID для iOS

Нативный Objective-C и UIKit. Минимальная версия iOS 16.4, архитектура arm64. Оригинальный интерфейс MAX работает в WKWebView. Сохранённая авторизация защищена Keychain.

## Сборка

На macOS установите Xcode с iOS SDK и [xtool](https://github.com/xtool-org/xtool/releases/tag/1.25.1). На Linux требуется отдельно настроенный Darwin Swift SDK для xtool. Скрипт копирует в приложение [лицензию](../LICENSE) из корня репозитория. Из этого же каталога запустите

```sh
ios/build.sh
```

SwiftPM собирает исходные файлы в LabID, xtool формирует приложение. Скрипт проверяет архитектуру и версию iOS, ресурсы, разрешённые схемы и отсутствие профиля подписи. Готовые файлы лежат в `ios/build/LabID-unsigned.ipa` и `ios/build/validation.json`.

Подпись выполняется отдельно. Для доступа к ранее сохранённому входу сохраняйте прежнюю команду подписи и идентификатор `ru.pixdev.labid`. Не удаляйте существующий профиль для проверки новой сборки.

## Тесты без аккаунта

На Linux с clang, GCC, GNUstep Base и Node 24 из корня проекта выполните

```sh
node --test ios/tests/*.test.mjs
for suite in ios/tests/run-*.sh; do sh "$suite" || exit 1; done
```

Оба клиента проверяют одинаковые 37 примеров из [protocol-vectors.json](tests/protocol-vectors.json). В наборе есть корректные кадры и повреждённые сообщения, которые клиент должен отклонить.
