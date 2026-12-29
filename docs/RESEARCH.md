# MAX / Digital ID: накопленные знания

14.10.2026, native v6: добавлена оболочка SFSafariViewController для website WebAuthn без signing-dependent Associated Domains. Нативный max:// обработчик — отдельный механизм; он не присваивает чужой HTTPS origin. Точный photo callback iPhone ещё не наблюдался: поддерживается только уже известный type=4/code/state. PWA pairing переносит ту же MAX-cookie без смены устройства/профиля. Официальный photo link не принимает caller state; используется явно начатое, одноразовое разрешение live session/device и реальная проверка кода MAX. Prepared ESIA state всегда проверяется прежним строгим путём. См. ios/README.md, ios/NATIVE_VALIDATION.md.

Дата передачи: 12 октября 2026, Europe/Moscow. Здесь факты отделены от гипотез. Не содержит токенов, паролей, номера владельца, документов или ссылок с кодом авторизации.

## Доказано владельцем на прототипе

- Safari/web-сессия MAX авторизуется через подтверждение QR; при 2FA используется op115.
- Авторизация сохраняется в браузерном IndexedDB (AES-GCM, non-extractable CryptoKey) и восстанавливается после refresh без нового QR. Отчёт v8 от 21:09:15 подтверждает восстановление, op19, launch160 и HTTP200 security/biometry.
- Цифровой ID бот имеет ID `8250447`. Launch выдаёт URL на `digital-id.max.ru`, подписанная авторизация находится в fragment WebAppData.
- При несовпадающих номерах аккаунта MAX и Госуслуг официальный MAX показывает отказ. В новом отчёте v9 от 21:18:36 сервер вернул **`ERROR_PHONE_MISMATCH`** в результате запуска после callback. Наш клиент показывает настоящий отказ, а не выдуманный UI результат.
- До исправления startParam: callback105 и launch160 выглядели «успехом», GET data_url возвращал HTTP200 `{status: failed}`, create-lite-profile — HTTP400 `NO_GOSUSLUGI_LINK`. Причина неправильного сообщения в прототипе: результат запуска игнорировался.
- **Не проверено:** успешная привязка при совпадающих номерах, выпуск профиля, создание защищённого токена, работающий QR и полный replacement MAX.

## Транспорт MAX

Endpoint: `wss://api.oneme.ru/websocket`. HTTP Origin при upgrade: `https://web.max.ru`.

Кадр protocol10: 10-byte header, byte0=10, byte1=cmd, signed big-endian int16 seq в bytes2–3, signed big-endian opcode в bytes4–5, compression byte6, 24-bit payload length в bytes7–9. Payload MessagePack. Cmd0 запрос/push, cmd1 успешный ответ; другие cmd — отказ. При compression применяется LZ4 block. MessagePack extension1 рекурсивно декодирует вложенное значение; без него pollInterval и другие числовые поля приходили объектами extension.

Прототип ограничивает распаковку 8 MiB, кадры браузера 64 KiB и разрешает только нужные операции. Не синхронизирует историю чатов/контакты. Keepalive: op1; входящий ping ответить тем же seq с cmd1. Нужны очистка pending, таймауты, повторное соединение после фона/сна, защита от ответа предыдущего поколения.

| Op | Назначение | Payload / ответ |
|---|---|---|
| 6 | sessionInit | `{deviceId,userAgent}`; device ID постоянный |
| 17 | запрос кода | `{phone, type: START_AUTH/RESEND, language: ru}` → временный token |
| 18 | подтверждение кода | `{token,verifyCode,authTokenType: CHECK_CODE}` → tokenAttrs.LOGIN.token или passwordChallenge |
| 224 | CAPTCHA WEB | `{source:auth,identifier:phone}` → link; captchaToken для op17 |
| 19 | login | token; chatsCount0, interactivefalse, sync-поля0, presenceSync-1 |
| 105 | externalCallback | `{url}` → botId/startParam, иногда вложенные data/result/response |
| 106 | share phone miniapp | `{botId:8250447}` → phone/hash/authDate; формат bridge проверить |
| 115 | проверка пароля 2FA | `{trackId,password}` → tokenAttrs.LOGIN.token |
| 160 | WebApp launch | `{botId:8250447,startParam?}` → url с WebAppData |
| 288 | создать QR login | null → trackId/qrLink/ttl/pollInterval |
| 289 | poll QR | `{trackId}` → status.loginAvailable |
| 291 | закончить QR login | `{trackId}` → LOGIN token или passwordChallenge |

17/18 основаны на открытом коде Komet, **в новом проекте ещё не проверены на MAX**. Komet Android добавляет поле mode из callsSeed и fingerprint; переносить Android fingerprints в WEB вслепую нельзя. Новый проект использует проверенный WEB handshake, имя `Lab ID`. ios в WebAppPlatform — совместимость запуска официального UI, не свидетельство доступности нативной биометрии Safari.

## Авторизация ID API

Base origin: `https://ext-api.max.ru`. Заголовок `Authorization: #WebAppData=<signed initData>`, Origin/Referer `https://digital-id.max.ru`. Нельзя декодировать/пересобрать подписанные данные и считать их валидными; сервер проверяет подпись. Device ID должен соответствовать sessionInit и BiometricManager.getInfo.

| API | Назначение / наблюдение |
|---|---|
| GET /v3.1/digital-id/security-status | HTTP200 success в прототипе |
| GET /v2/digital-id/biometry-status | HTTP200 success в прототипе, не означает реальную биометрию браузера |
| POST /digital-id-verify-photo | `{device_id}`; not_found на тестовом аккаунте |
| GET /v3/digital-id/create-esia-link?need-data-url=true | data.state/data_url/url |
| GET signed data_url | нормализовать /api/esia/v1/ → /api/esia/v2/; status in_progress/failed/готовый ответ |
| POST /v2/digital-id/get-user-docs | старый state-only метод, в актуальном потоке не нужен |
| POST /v2/digital-id/create-lite-profile | `{device_id}`; NO_GOSUSLUGI_LINK, DIGITAL_ID_ALREADY_EXIST, PHONE_MISMATCH |
| DELETE /v3.1/digital-id/delete-profile | официальный prepareConnectDocuments удаляет профиль/локальные токены перед новой ссылкой; не выполнять автоматически для отладки |
| POST /v3.1/digital-id/create-token | `{token,device_id,photo_hash?}` → timestamp; PIN-derived token и salt |
| POST /v3.1/digital-id/authorization | защищённый вход в ID, требует изучения и реального теста |
| POST /v4.1/digital-id/generate-qr | защищённый QR, пока не реализован/не проверен |

data_url может быть абсолютным `ep.oneme.ru` или относительным URL. Допустимые публичным CSP сервиса origins: self digital-id.max.ru, ext-service.oneme.ru, ext-api.max.ru, ext-api2.max.ru, ep.oneme.ru. Нормализация только участка `/api/esia/v1/`; URL с другой целью не использовать. Только HTTPS, без credentials/port/hash. Нельзя журналировать полный подписанный path/query. Старый слишком узкий allowlist давал ложный invalid_data_url.

Cloudflare Workers: `redirect: error` фактически бросал TypeError, несмотря на типы. Использован manual, редиректы не следуются. В WS pair нужно `binaryType=arraybuffer` до accept для обеих сторон: CF может по умолчанию выдавать Blob. Эти специфические ограничения Cloudflare для нового Node-сервера не нужны, но сохранены в историческом прототипе.

## Возврат из Госуслуг

Проверенный callback shape: `https://max.ru/:current?externalCallback=1&type=4&code=<short-lived authorization code>&state=<state>`. Иногда / вместо /:current. Код короткоживущий (наблюдалось около четырёх минут), одноразовый. JWT exp — только advisory проверка; подпись проверяет MAX. Не считать чтение payload успешной авторизацией.

Правильный алгоритм: проверить адрес/тип/state/expiry → op105 по авторизованному MAX socket → найти botId/startParam → op160 с тем же startParam → проверить и использовать новый подписанный WebAppData → **прочитать итог из startParam и initDataUnsafe.start_param**.

Официальный парсер: прямые известные ERROR_* — бизнес-ошибка; иначе base64url decode + JSON объект с параметрами запуска. Код уже обрабатывает прямые ошибки и guError JSON без сохранения произвольного содержимого.

Известные коды: ERROR_PHONE_MISMATCH, ERROR_PHONE_NO_GRANTS, ERROR_DIFFERENT_PHOTO_ALREADY_EXISTS, ERROR_ACCESS_DENIED, ERROR_ACCOUNT_NOT_TRUSTED, ERROR_STATE_NOT_FOUND, ERROR_ACCOUNT_ALREADY_TAKEN, ERROR_OID_MISMATCH, ERROR_UID_MISMATCH, ERROR_DIFFERENT_ACCOUNT_ALREADY_BOUND.

HTTP200 с failed не заменять на PHONE_MISMATCH: только конкретный серверный код даёт право показать эту причину. Даже callback без известного error code ещё не доказывает привязку; проверить передачу данных и реальный ID API.

**Ограничение автовозврата:** конечный адрес принадлежит max.ru. Safari PWA localhost/собственного домена не может зарегистрировать чужой universal link. Service worker перехватывает только свой origin/scope. Изменение параметра redirect_uri без регистрации у ЕСИА не является разрешением. Не проксировать страницы логина Госуслуг через Lab ID. /callback в проекте — обработчик, а не готовое решение этой интеграции.

## Оригинальная страница и bridge

Публичные ресурсы, исследованные 12 октября: `https://digital-id.max.ru/`, `/bridge.js?v=3`, `/assets/index-CrRi30M3.js`. Ресурсы могут измениться; файл именованный hash не вечный API.

Оригинальная страница запрещает произвольное iframe-встраивание. Официальный bridge внутри iframe принимает postMessage только от origins max/oneme.ru, поэтому новый проект открывает оригинальный HTML верхним документом и предоставляет window.WebViewHandler до bridge.js. HTML получает подписанный hash, точный platform/version/deviceName и наш transport adapter. SPA ожидает boot path `/`; `/id` только серверная точка входа. API fetch/XHR перенаправляется на фиксированный серверный proxy, исходные auth cookies Госуслуг не передаются.

Bridge postEvent(type, JSON args) добавляет requestId; для ответа требуется `WebApp.receiveEvent(type,{requestId,...result})`. Error payload `{error:{code}}`. QueryId добавляется оригинальным bridge автоматически. secure/device storage setItem `{key,value}`; removeItem value null; getItem `{value}`; missing key symbolic client error.

BiometricManager init ожидает `{available,accessRequested,accessGranted,type,tokenSaved,deviceId}`. Нельзя подделывать `tokenSaved`, FaceID success или deviceId. Komet содержит заглушки нативной биометрии; не переносить их как рабочую защиту. При передаче новая реализация честно сообщала unavailable. В 0.2.0 реализован WebAuthn adapter с server verification; реальная проверка на устройстве остаётся невыполненной (см. локальное продолжение ниже). Настоящий веб-аналог должен опираться на WebAuthn с server verification и продуманным хранением ID-token.

NFC, яркость, защита скриншотов, camera/code reader, download/share имеют отдельные события. Safari поддерживает не всё; недоступные операции должны быть честно неподдерживаемыми, а не silently successful. Event bridge и оригинальный UI требуют настоящей проверки.

## Источники

Komet pinned source commit `1ae07312b2d0c6d667a3760ac41f20f3d9891463`:

- https://github.com/KometTeam/Komet/blob/1ae07312b2d0c6d667a3760ac41f20f3d9891463/lib/backend/modules/account.dart
- https://github.com/KometTeam/Komet/blob/1ae07312b2d0c6d667a3760ac41f20f3d9891463/lib/backend/modules/account/account_models.dart
- https://github.com/KometTeam/Komet/blob/1ae07312b2d0c6d667a3760ac41f20f3d9891463/lib/backend/modules/webapp.dart
- https://github.com/KometTeam/Komet/blob/1ae07312b2d0c6d667a3760ac41f20f3d9891463/lib/core/protocol/opcode_map.dart
- https://github.com/KometTeam/Komet/blob/1ae07312b2d0c6d667a3760ac41f20f3d9891463/lib/core/webpush/web_push_service.dart

Исторические отчёты владельца в docs/evidence/: v8 restore и v9 phone mismatch. Полных auth callbacks в архиве нет.

## Локальное продолжение 12.10.2026, версия 0.2.0

Подтверждены реальный QR-вход/2FA и restore оригинального ID после сборки, restart и down/up на ПК владельца. Устройство и вход в зашифрованном томе остались без изменения. Детальная матрица — VALIDATION.md.

В актуальном публичном WEB-клиенте op224 запрашивает CAPTCHA: {source:auth,identifier:phone}. op17 передаёт captchaToken. MAX выдаёт id.vk.ru/not_robot_captcha. Его CSP разрешает frame-ancestors web.max.ru web-test.oneme.ru *.web-test.oneme.ru; localhost/свой домен не разрешены. JS отдаёт VKCaptchaGetResult в window.parent, поддержки opener не найдено. Регистрация собственного origin или поддерживаемого возврата у владельца интеграции ещё не получена. Мы не убираем CSP и не выдаём вставку токена за телефонный вход.

Исследованы текущие публичные assets digital-id index-mRGfIcbl.js и WEB layout 0.DhOwlT5a.js / transport Bn2ajrGW.js. Evidence/public-source-manifest.json фиксирует публичные источники и SHA-256; авторизационных данных там нет. Точные публичные заголовки CAPTCHA — evidence/captcha-origin.json.

WebAuthn сервер реализован с обязательными UP/UV, проверкой подписи, challenge/origin/RP ID/counter/replay. Биометрический ID-token выдаётся только после assertion и хранится в encrypted vault. Это веб-проверка пользователя, не доказательство именно Face ID или совместимости с MAX create-token/QR. Реальные native-bridge операции ID ещё требуют действия владельца и E2E проверки.

Автовозврат ЕСИА остаётся отдельным ограничением: текущий create-esia-link не предоставляет параметр регистрации нашего redirect origin; наличие /callback не позволяет владеть max.ru. Не открывались страницы Госуслуг с владельцем в этом запуске, старые callback не использовались.



## Phone / single-device login — 13.10.2026

Позднее в отчёте владельца от 13.10 подтверждены реальные WebAuthn register/authenticate/update с успешной серверной verification, создание token и HTTP200/status success authorization. Это не доказывает именно Face ID, действующий QR или успешное создание фото. Старые формулировки «только синтетически» выше относятся к предыдущим этапам.

Повторные passkey объясняются updateBiometryToken официального UI: updateToken(null), затем updateToken(newToken). Добавлена краткая серверная авторизация только этих записей после проверенного UV; чтение требует нового assertion. Дедупликация/очередь клиентских церемоний не подменяет серверную проверку.

Публичный bundle /assets/index-CnkwXq0p.js проверен без авторизации 13.10: createPhoto=gosuslugi://trustedphoto/create, installApp=https://www.gosuslugi.ru/help/mobile. Official openCustomSchemeLink ждёт blur/document.hidden до 2 секунд и затем предлагает installApp. Прежняя HTTPS-only политика адаптера блокировала фото-схему, что совпадает с external_denied/fallback в отчёте. Теперь разрешена только эта точная схема без query/fragment; её открытие не объявляется native/photo success.

Исправлен порядок WEB-входа: op17 выполняется первым, op224 только после реального captcha.validation-failed. Если ответ требует CAPTCHA на чужом origin, известное ограничение frame-ancestors сохраняется. Это не доказательство живого успешного OTP: тесты синтетические, SMS владельцу не отправлялись.

Komet текущего публичного commit 1ae07312b2d0c6d667a3760ac41f20f3d9891463 добавляет mode из callsSeed/deviceId и строит ANDROID userAgent; эти параметры не перенесены в WEB вслепую. Komet разбирает :auth как вход, а официальный MAX Apple association разрешает /*, кроме /. В Lab ID добавлена кнопка оригинальной ссылки max.ru/:auth, из которой создан QR. Ссылка только в памяти текущей попытки; QR оставлен в раскрываемом fallback для другого экрана. Реальная обработка этой ссылки установленным MAX/iOS и возврат в Safari PWA ещё требуют проверки. Источники и security findings — SECURITY_AUDIT_2026-10-13.md.

## 14.10.2026 — v5: проверка возврата с фото

Отчёт владельца прочитан как данные, старые callback не отправлялись. Свежая диагностическая сессия на сервере получила security-status success/token_level lite с совпадающим device_id и digital-id-verify-photo lite_valid без photo. Локальной photo::digitalId нет. Это подтверждает отсутствие передачи фото в эту сессию Lab ID, но не устанавливает, почему Госуслуги показывают существующий ID. Вход в рабочий native MAX владелец не проверяет из-за риска изменения привязки.

Публичный официальный bundle index-BWZj5Kvz.js (версия 1.38.0) проверен: createPhoto открывает gosuslugi://trustedphoto/create и закрывает миниапп; verifyIdentity различает lite_valid/photo_created/valid/device_mismatch. Только photo_created с данными photo запускает официальный upgrade flow. Hash-запросы и create/delete/update-token при диагностике не выполнялись.

Кнопка «Я вернулся» теперь явно проверяет свежий ответ API без photo_hash; lite_valid не вызывает бессмысленный reload и показывает отсутствие фото. Отдельная «Проверить фото ID» доступна из меню даже после потери transient UI. Только photo_created с фото либо valid с локальной копией предлагает переход в официальный ID; дальнейшие PIN/upgrade действия остаются в оригинальном UI. Ожидание сохраняется при reload в sessionStorage, отмена очищает его. Автоматический callback чужого max.ru не реализован и не заявляется.

Фото/подпись/credential/document values не отдаются из диагностического endpoint и не журналируются. Добавлены фиксированные статусы verify-photo и action mapping для читаемого отчёта. Профиль, device_id, MAX token, PIN и passkey не меняются этой проверкой. Реальное получение фото владельца остаётся нерешённым; сообщение «ID уже есть» не является успехом передачи фото.

## 14.10.2026 — уточнение после подтверждённого фото владельца

Новый скриншот Госуслуг показывает «Фото подтверждено» и кнопку «Продолжить в MAX». Это подтверждает фото в Госуслугах, но не передачу callback в Lab ID. Новый отчёт: 18:05:51Z официальный boot verify-photo -> lite_valid; 18:05:56Z переход в приложение Госуслуги; 18:06:42Z и 18:06:50Z ручные photo.checked -> not_found/hasPhoto false. После перехода отсутствует externalCallback105 в сессии Lab ID. Удаление профиля нашим приложением в этом интервале не зафиксировано; причина смены статуса на backend неизвестна.

Публичный официальный web bundle web.max.ru/_app/immutable/chunks/Cdo8IOYe.js проверен без авторизации: hli передаёт URL в opcode105, затем открывает miniapp с botId и возвращённым startParam/entryPoint externalCallback. Свежий запуск/опрос verify-photo не заменяет этот шаг. Komet main lib/core/links/deep_link_service.dart и lib/backend/modules/webapp.dart подтверждают обработку native external callback и новый launch. Эти источники не доказывают точный тип/state конкретного фото-callback владельца; расширять type/state allowlist по предположению нельзя.

v5 не решила получение фото, а только сообщила backend status. Новая передача фото ещё не реализована. Запросов к активным vault-сессиям не выполнялось в этой диагностике. Старые ссылки не импортировались, настройки ingress/профиль/ключи не менялись. Возможность получить свежую ссылку с кнопки завершения в iOS выясняется у владельца; ссылку в чат не запрашиваем.

Дополнительная проверка 14.10, после уточнения времени: вложенный отчёт заканчивается 18:07:37Z, скриншот меню 21:11 MSK позже него. По разрешённому SSH прочитан только редактированный persistent audit log с фильтром correlation/time, без vault, токенов и upstream запросов. В 18:09:34Z и 18:10:24Z зафиксированы DELETE delete-profile success в официальном повторном connect-documents flow; в 18:10:17Z и 18:10:46Z ESIA callbacks NO_ERROR_CODE; далее verify-photo lite_valid и пять photo.checked lite_valid без фото в 18:10:58–18:11:29Z. Это не фото-callback success; NO_ERROR_CODE документов не доказывает upgrade/передачу фото. Диагностика этого запуска не выполняла удаление/создание профиля.

Владелец подтвердил: удержание кнопки завершения фото не предлагает копирования/браузера. Попытка по Apple TN3155 выбрать Safari через neutral max.ru/:current link в Notes не помогла — завершение снова открывает MAX. Сама neutral HTTPS ссылка подтверждена публичным AASA max.ru (NOT /, /*); неизвестно, использует ли Госуслуги HTTPS universal link или custom max scheme при фактическом завершении. Вариант Notes не выдавать за рабочий. Для существующего native-photo flow свежая ссылка завершения в PWA недоступна; способ исправления передачи фото в чистой Safari PWA не найден. Никаких изменений runtime/ingress/профиля в этом запуске не установлено; остаётся v5 с диагностикой, без заявления о работающем фото.

## 15.10.2026 — native callback / standalone
Отчёт (4): native.pair_started/finished присутствуют; native.photo_started есть, результат native callback не дошёл до сервера. Скриншот — отклонение в локальной оболочке unknown type; значения/структура URL отсутствуют в старом отчёте. Actual MAX/Gos URL не установлен. Актуальные публичные Komet deep_link_service/webapp берут externalCallback=1 без проверки type=4; отдельный MaxWebAppLink с startapp разрешается links.linkInfo op89, затем botId/startParam op160. Native0.4 поддерживает оба паттерна (photo intent, bot8250447 validation), но actual owner callback ещё непроверен. Документный ESIA state не понижается до photo flow. API/data credentials идут напрямую на фиксированные MAX hosts; оригинальный web UI загружается с MAX. LA/Keychain заменяет WebAuthn только в новой native app; legacy PWA crypto verification сохранена. Подробнее ios/README.md.

## 15.10.2026 — новый native report0.4.1

Вход уже восстановился: MAX19/160 успешны и показан оригинальный ID. Возврат фото отклонён в LinkShape/Base до105; status unrecognized по коду означает nil или >20000 characters. Delegate URL nonnull указывает на старый лимит; точный payload в отчёте не содержится и повторно не запрашивался. Native0.5 передаёт большой signed callback/startParam целиком (bounded4MiB), сохраняя origin/intent/bot/state validation. Large synthetic tests подтверждают отличие от0.4.1; реальная передача фото остаётся отдельной E2E проверкой.



## 15.10.2026 — контракт нативной карточки и автоответов

В текущем официальном bundle universal QR: /v3.1/digital-id/user-qr → data.session_id; в QR передаётся сам session_id, период refetch 15000ms. Авторизация: v.3.1:HMAC-SHA256(pin_salt::digitalId,PIN), затем /v3.1/digital-id/authorization; локальное фото photo::digitalId. Метка создания сравнивается строго по типу и значению, допускает число и строку. Контракты 19/53/32/49/64 проверены в публичных Komet modules по commit 1ae07312b2d0c6d667a3760ac41f20f3d9891463. Никаких owner credentials/callback в исследование не импортировано.


## Native 1.1.1 — уточнение контрактов оригинала

В .research/official-current.js YM.set сохраняет {data,timestamp,ttl}, XM использует localStorage, ZM — WebApp.SecureStorage; cN.storage=XM. Snapshot profileLevel определяет повторную profile_created подсказку. Router HB — memory router с initialEntries(loader): его URL-пути нельзя загружать HTTP. OB декодирует base64 JSON startParam с docAlias; именованные документы запускаются через этот параметр. Отдельная проверка sj(length22) относится к v4 qr-verification, не является контрактом v3.1 user-qr. Проверен публичный /assets/Qr-w4sfbufO.js: кодирует полученную строку data непосредственно, без преобразования URL или фиксированной длины22.
