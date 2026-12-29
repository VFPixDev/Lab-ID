## Дополнение 1.2.4 — 16.10.2026

Перед реальным delete-profile от оригинального main-frame добавлено request/page-bound native подтверждение с TTL 60 секунд и проверками active/unlocked/visible/login. Отмена, background/inactive, смена страницы, bridge timeout/pagehide/AbortSignal/XHR abort отменяют ожидающее решение. Только явное одобрение текущего диалога передаёт DELETE в API; уже отправленную операцию отмена откатить не может. HTTP/server success при отмене не подделывается. Логи решения содержат только фиксированный статус и тайминг. Missing local setup не ослабляет device/timestamp binding и не переносит метку с сервера. Связанные guards/bridge проверены синтетически; реальный UIKit/действующий профиль не изменялся агентом.

# Проверка безопасности Lab ID 1.0 — 15.10.2026

Проверены NativeApp.m, LabCore.m, LabProtocol.m, LabUI.m, native-bridge.js, Info.plist, Dockerfile, Makefile, проверяющий скрипт IPA и тесты. Это аудит исходного кода и локальные проверки, а не независимый пентест iOS или гарантия отсутствия уязвимостей у MAX/Госуслуг.

## Исправления перед выпуском

| Место | Исправление |
|---|---|
| Биометрия и фон | LAContext инвалидируется при закрытии соединения/уходе в фон. Результат привязан к поколению авторизации, account Keychain фиксируется до асинхронного чтения. Старый результат не выдаёт token и write grant. |
| Блокировка оболочки | Проверка при холодном запуске с сохранённым входом; отмена не обходит блокировку через короткий повторный фон. Успех LA, пришедший до foreground notification, ожидает активного состояния. Сам уход в фон аннулирует этот успех. |
| API URL | Одна общая allowlist используется нативным API и bridge до создания NSURL. Проверяется исходная строка, включая encoded control/dot/backslash/double-encoding в адресе; запросы на чужие hosts, с userinfo/портом/fragment и dot segments запрещены. |
| XHR | Пустой/невалидный JSON не превращает HTTP-ответ в сетевую ошибку. Поколение запроса исключает результат после abort/reopen. |
| Legacy transfer | Убраны endpoint импорта, кнопка PWA и схема labid. Исполняемый файл проверяется на отсутствие id.pixdev.ru и pairing export endpoint. |

## Сохранённые границы

- Record: AES-256-CBC/PKCS7 с случайным IV и HMAC-SHA256 по ciphertext/IV, отдельные половины случайного 64-byte key. MAC сравнивается до расшифровки, файл пишется atomic/NSFileProtectionComplete и исключён из backup. Ключ — Keychain WhenUnlockedThisDeviceOnly. Неудача чтения существующего record не создаёт поверх него новую запись.
- ID-token: Keychain WhenPasscodeSetThisDeviceOnly + biometryCurrentSet; account связан с MAX token/device. Чтение требует реальной LocalAuthentication/Keychain-проверки. Краткий write grant не выдаёт повторное чтение. Изменение набора биометрии может потребовать существующий PIN ID.
- Bridge принимает только main frame HTTPS digital-id.max.ru. Ответ связан с nonce страницы; переход на чужую страницу не получает native API. HTTP и WS имеют фиксированные destinations, штатную TLS-проверку, лимиты размера/глубины/таймаутов и числа pending requests. Native HTTP redirects запрещены.
- Госуслуги открываются отдельно. Их формы, cookies, пароли и коды не перехватываются и не проксируются.
- Документный возврат требует exact state/type4/TTL. Фото — отдельный одноразовый intent/TTL и реальный ответ MAX105; startapp resolution требует bot8250447. Код не повторяется автоматически. HTTP200/status failed и ERROR_PHONE_MISMATCH не объявляются успехом.
- URL, signed launch, фото, документы, пароль, телефон, PIN, token и state не пишутся в отчёт. Диагностика содержит фиксированные этапы/операции, разрешённые status/error enums, длины, корреляцию и время. Краевые полосы WKSnapshot живут только в памяти; полноэкранный снимок документов не сохраняется.
- Выход требует явного подтверждения и очищает локальный вход/хранилище; профиль ID в MAX не удаляется. Сбой сети не стирает вход. Удаление/замена профиля остаётся эффектом оригинального интерфейса по действию владельца.

## Проверки и ограничения

46 backend tests, 8 bridge tests, 29 golden/malformed protocol vectors, 3000 random malformed frames; большие синтетические callbacks/startParam, строгий state, QR destination/TTL, API allowlist/redaction. `npm ci`, `npm run check`, `npm audit --omit=dev` (0 vulnerabilities), compose config/build/health выполнены локально. Нативная сборка использует только public frameworks; IPA не содержит embedded provisioning/signature и зависит от подписи владельца.

Ни GNUstep, ни компиляция не проверяют настоящий Face ID/Keychain/UI на iPhone. Рабочий фото flow в 0.5 подтверждён владельцем; изменения блокировки 1.0 требуют проверки после установки. Проверка QR считывателем и телефонный OTP/CAPTCHA не выполнены.

Схема max:// не эксклюзивна: MAX/Komet могут конкурировать за обработку. Чужой HTTPS-домен max.ru приложению не принадлежит. Нельзя гарантировать блокировку всех скриншотов/съёмки экрана. Оригинальный удалённый UI MAX остаётся доверенным кодом внутри строгого origin; изменение upstream API может нарушить совместимость. Используемый cross compiler/SDK — сторонние инструменты с закреплёнными версиями, не независимо аудированные здесь. Доступ root/jailbreak и компрометация iOS вне границ этой проверки.

Очистка production описана в `SERVER-DECOMMISSION-1.0.md`. Общие сертификаты и остальные сайты не относятся к удаляемому приложению. Для выбора только известных cache records применяется фильтр ID из [Docker documentation](https://docs.docker.com/reference/cli/docker/buildx/prune/), без глобальной очистки Docker.
