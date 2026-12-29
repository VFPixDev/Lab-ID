# Аудит безопасности Lab ID — 13.10.2026

Проверен самостоятельный root: src, public, tests, npm lockfile, Dockerfile, compose, журналирование и хранение. Модель: личная Safari PWA, один Node-процесс, localhost по умолчанию, будущий отдельный HTTPS ingress. Проверка исходников и синтетические негативные тесты; это не внешний пентест опубликованного сервера. Номер, OTP, 2FA и старый callback владельца не использовались. ID-профиль не менялся.

## Находки и исправления

Приоритеты описывают риск до правки и не являются CVSS/CVE-оценками.

| Приоритет | Находка | Исправление и проверка |
|---|---|---|
| Высокий | Произвольная короткая строка в code/error могла пройти редакцию журнала; вложенные метаданные и имена ключей console также могли содержать личные данные | Значения code/error — строгий список известных ошибок, вложенные числовые поля редакцируются. Неизвестные bridge-типы записываются как unsupported_bridge; console сохраняет число полей, не их имена. Тест коротких секретов/вложенных значений |
| Высокий | Не было ограничения попыток OTP/2FA и создания анонимных записей | Бюджеты по реальному сетевому peer и браузеру; X-Forwarded-For не используется как доверенный адрес. 429/Retry-After, блокировка параллельных auth-операций, квоты сессий/vault. HTTP-тест перебора без запросов MAX |
| Высокий | Не было CSP/защиты от встраивания страницы | CSP: script self + nonce, запрет object/base/внешних соединений, frame-ancestors none; X-Frame-Options DENY, CORP, Permissions-Policy. Signed inline boot получает nonce. Retry logout вынесен в локальный JS. HSTS при HTTPS |
| Высокий | HTTP 200 с failed мог сохранять state; state был бессрочным и допускал параллельную/повторную обработку | Только status success подготавливает state; TTL 20 минут, сравнение состояния, блокировка конкуренции, потребление после принятия op105. Реальная business-ошибка остаётся ошибкой. Тесты failed/expiry/concurrency/replay/PHONE_MISMATCH |
| Средний | Предавторизационная cookie сохранялась после входа, память не проверяла expiry; одновременный restore мог создавать два объекта сессии | Cookie ротируется после принятого MAX login и сохранения encrypted record; deviceId/auditId сохранены, старый record удалён. Загрузка одного cookie сериализована, expiry/closed/request-session binding проверяются |
| Средний | Тела upstream читались полностью до проверки размера, cache ограничивался количеством файлов | Потоковые пределы: asset 16 MiB, JSON ID 8 MiB, HTML 2 MiB; cache до 64 MiB/200 файлов; предел параллельных HTTP-запросов и соединений |
| Высокий для доступности | Ошибочный абсолютный URL повторно разбирался в catch, создавая необработанное исключение | Catch использует уже разобранный pathname; последняя защита promise. HTTP-тест malformed URL и дальнейшего health |
| Средний | Контейнер имел записываемую корневую FS и не имел ресурсных квот | read_only, writable volumes data/logs и tmpfs, 768 MiB RAM, 128 процессов, 1 CPU. Non-root, cap_drop ALL и no-new-privileges сохранены |
| Средний | Конфигурация допускала небезопасный публичный HTTP origin | Публичный origin требует HTTPS; HTTP разрешён только для loopback. Credentials/path/query/fragment в PUBLIC_ORIGIN запрещены |

Существующие encrypted записи и deviceId сохранены при rebuild. Ротация применяется к новым успешным входам, не мигрирует старый ID-профиль. Временная ошибка сети не удаляет token. Квота запрещает создание новых записей при заполнении, не удаляет действующие записи автоматически.

Пределы rate limiter находятся в памяти одного процесса и сбрасываются при рестарте. За reverse proxy peer обычно один; это консервативный общий бюджет, подходящий личному приложению, а не распределённая защита публичного многопользовательского сервиса.

## Что остаётся риском

1. **Доверие к официальному JS.** HTML и assets цифрового ID загружаются с digital-id.max.ru и выполняются в origin Lab ID. CSP ограничивает внешние загрузки/встраивание, но разрешённый first-party JS может вызывать разрешённые API. Автоматическое криптографическое закрепление/ревью всего дерева обновляемых модулей не реализовано. Компрометация upstream или самого Node-процесса не закрыта этим аудитом.
2. **Ключ vault и encrypted данные в одном Docker volume.** Шифрование скрывает значения в отдельных файлах/логах, но копия всего volume вместе с .vault-key позволяет расшифровать записи. Backup нужно защищать как секрет; для иной модели угроз необходим отдельный secret/key storage. Файл ключа не переносился и не заменялся.
3. **Публикация ещё не проверена.** Для личного использования публичный HTTPS ingress следует закрыть собственным контролем доступа и защищать data/log volumes. Host/Origin должны сохранять PUBLIC_ORIGIN. Внешняя публикация, сертификаты и DDoS не тестировались и не включались.
4. **Реальные Safari/ID действия.** WebAuthn криптографически проверяется сервером и тестируется синтетически, но Face ID/реальный ID-token/действующий ID QR и оригинальный UI с новым CSP на устройстве остаются E2E-проверками владельца. Автоматический возврат Госуслуг с max.ru не добавлен.

## Вход по номеру и на одном телефоне

Телефонный вход теперь сначала выполняет обычный WEB op17. Успешный ответ переводит к OTP; CAPTCHA запрашивается только после настоящего captcha.validation-failed. Ранее Lab ID всегда начинал с op224, даже если обычный запрос кода мог пройти. Синтетический тест проверяет оба пути и отказ запрещённого origin. Живой успешный phone/OTP flow после изменения не заявляется: если MAX требует CAPTCHA с frame-ancestors web.max.ru, Safari PWA её встроить не может; CSP не снимается и CAPTCHA не проксируется.

Komet проверен по commit 1ae07312b2d0c6d667a3760ac41f20f3d9891463. В account.dart op17 получает mode, вычисленный из callsSeed/deviceId; api.dart строит ANDROID userAgent. Эти параметры не переносились в WEB и не выдавались за совместимость Safari. Сравнение не является доказательством успешной авторизации Lab ID через мобильный протокол.

Добавлен путь: «Подтвердить вход в MAX» → «Открыть подтверждение в MAX». Отдаётся та же оригинальная HTTPS-ссылка max.ru/:auth, из которой построен QR; никаких новых или локально подписанных кодов нет. Сервер и клиент проверяют origin/маршрут/credentials/port/fragment. Ссылка только в памяти и href, не в storage/логах/SW cache; referrer не отправляется. После возврата из MAX проверяется вход, подхватываются действующая попытка и 2FA. Повторный запрос активного QR возвращает эту же попытку.

Официальный Apple association MAX на дату проверки разрешает все пути кроме корня; Komet разбирает :auth как MaxAuthLink. Это подтверждает обоснованность перехода, но не доказывает конкретный обработчик в установленной версии MAX/iOS. Реальный переход, подтверждение и возврат Safari PWA на одном iPhone остаются непроверенными. В QR-экране честно оставлен альтернативный путь через другой экран, если OS не откроет ссылку.

Источники: [Komet account](https://github.com/KometTeam/Komet/blob/1ae07312b2d0c6d667a3760ac41f20f3d9891463/lib/backend/modules/account.dart), [Komet API](https://github.com/KometTeam/Komet/blob/1ae07312b2d0c6d667a3760ac41f20f3d9891463/lib/backend/api.dart), [Komet links](https://github.com/KometTeam/Komet/blob/1ae07312b2d0c6d667a3760ac41f20f3d9891463/lib/core/links/max_link.dart), [MAX Apple association](https://max.ru/.well-known/apple-app-site-association), [CSP frame-ancestors](https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Content-Security-Policy/frame-ancestors).

## Проверка

npm ci завершён: 0 известных уязвимостей. Итоговые npm test: 25/25; npm run check и Docker test stage успешны. docker compose config/up выполняются с loopback-публикацией и существующими томами. Проверены криптографический WebAuthn, токены/vault, рандомная ротация cookie, ограничение попыток, границы ответов, business failure и callback replay, SSRF/path/Origin/Host guards, логи, PWA assets.

Автоматическая UI-проверка через Windows Computer Use остановлена самим инструментом: URL policy enforcement не поддерживается текущим Firefox. В обход другого браузерного инструмента не использовалось; screenshot нового потока не получен. Не выполнялись реальные SMS, вход владельца, ESIA callback, создание/удаление профиля и защищённый QR.

Дополнение серверного пакета: nginx /upstream/ без cookie возвращает JSON 401 на входе. Node не создаёт там анонимную запись для неизвестной cookie, а проверяет существующую авторизацию. При отсутствии входа async proxy теперь возвращает корректный 401, не generic 500. Изменение покрыто HTTP-регрессией; nginx TLS/Basic/Host/Origin проверены отдельно.

## Серверный пакет v2: доступ владельца

Предыдущая nginx Basic Auth снята после добавления допуска в Node. HTTPS без конфигурации закрывается до создания MAX-сессий; регистрация владельца через Интернет отсутствует. Пароль задаётся интерактивной CLI в data volume: соль 32 байта, scrypt N=131072/r=8/p=1, сравнение timingSafeEqual; открытый пароль не хранится. Одновременно выполняются максимум две проверки; общие лимиты 6 попыток/мин и 30/час действуют независимо от клиентских cookies и forwarded IP. Это ограничение может временно задержать владельца при чужих попытках и не заменяет защиту от DDoS.

Допуск — __Host-lab_access, HMAC-SHA256, случайный 32-байтный nonce, expiry, 90 дней; Secure/HttpOnly/SameSite=Lax/Path=/. Продление при остатке меньше 30 дней. Проверка MAC/expiry серверная; флаг клиентского успеха не используется. Ключ подписи и scrypt-хеш находятся в .access.json с mode0600, запись атомарная. Смена пароля меняет ключ, отзывает все старые допуски, не удаляя MAX-записи. Компрометация data volume/хоста даёт доступ и к этому ключу: прежнее ограничение модели защиты сохраняется.

Приватные API/официальный ID/upstream требуют допуска устройства, затем собственных MAX/Origin/allowlist проверок. Публичны безопасные статические ресурсы, форма и минимальные status/health. Закрытие доступа в UI удаляет cookie в текущем браузере; копия украденной cookie действует до истечения/смены пароля. Это не заявлено как индивидуальный серверный отзыв устройства. События допуска пишутся с request/correlation ID и временем без пароля, cookie и сырого URL.

27 синтетических тестов включают подделку, expiry, продление, restart, смену пароля и отсутствие vault-записей до допуска. Отдельно проверен nginx HTTPS с настоящим Node и синтетическим паролем; Safari/Home Screen и реальный MAX остаются прежними непроверенными E2E.

## Пакет v3: сокращение повторных passkey

Чтение защищённого ID-token остаётся операцией со свежим криптографически проверенным UV assertion. После register/access/authenticate сервер держит в WeakMap допуск на 30 секунд: максимум одна очистка и одна запись замены, либо сразу одна запись. После отдельного verified clear разрешена только одна следующая запись. Допуск связан с live session object, MAX token, credential ID и counter; запись его не продлевает. После замены/expiry/ошибки/смены credential/MAX/restart допуск закрыт. Он не выдаёт token и не принимается по клиентскому флагу.

Это сознательное изменение прежней модели «отдельный assertion на каждую запись»: same-origin код с текущей MAX-cookie в течение короткого окна может выполнить эти ограниченные записи. Доступ к чтению от этого не расширяется. Проверены синтетически границы последовательности, expiry, counter/session binding, save failure и restart. Параллельные дубликаты в клиенте используют одну ceremony; разные операции идут последовательно.

Для фото разрешена лишь точная строка gosuslugi://trustedphoto/create из текущего публичного official bundle. Любые query/fragment/port/credentials/другие custom schemes блокируются. Открытие логируется как попытка, без заявления native/photo success. Госуслуги не проксируются, их credentials не перехватываются. URL/photo/callback в лог не записываются. BackButton передаёт официальный event, не создавая браузерных history traps.

## 14.10.2026: восстановление passkey и отмена ожидания

Проверка сохранённой привязки выполняется свежим UV assertion. Для восстановления утерянного ключа нужен активный MAX/browser session, допуск устройства и повторная проверка пароля Lab ID (scrypt, прежние общие лимиты). Cookie допуска сама по себе не разрешает замену. Пароль не сохраняется и не пишется в журнал. Одноразовое разрешение запуска регистрации нового ключа живёт только в WeakMap, 60 секунд; challenge/response проверяются как обычно, RP/origin/UV сохраняются. MAX token и прежний credential ID связаны с этой попыткой. До успешного verified registration старая запись и ID-token остаются; save failure откатывает изменения. Новый ключ защищает сохранённый token; удалённый в iOS ключ не требуется предъявлять.

Это явный механизм восстановления владельцем по паролю; его компрометация вместе с активной MAX-cookie/допуском позволяет привязать новый ключ. UI показывает эффект операции. Удаление привязки по повторно проверенному паролю удаляет биометрическую привязку и её token, не MAX-вход/профиль/устройство; API не удаляет ключ из системного менеджера iOS.

Отмена ESIA waiting использует ту же блокировку, что callback, атомарно очищает только state/expiry; при save failure значения восстановлены. Старый callback затем отвергается, не переиспользуется. Создание/удаление официального профиля не выполняется автоматически. Отмена фото очищает только transient UI подсказку; поздний install fallback не возобновляет отменённую подсказку.

14.10.2026 v5: добавлен защищённый photo status endpoint — внешний пароль/сессия MAX, same-origin, rate limit, фиксированный HTTPS MAX destination, fresh launch, таймаут и bounded response. Запрос без photo_hash; не создаёт/удаляет профиль и не обновляет ID token. Клиент получает только известный статус и флаги, не фото/подписи. Синтетические тесты проверяют отсутствие мутаций, concurrency, failures, анонимный/неавторизованный доступ. Реальный upstream photo-check после установки не проводился: auto-review отказ соблюдён.

## 14.10.2026 — native v6
Pairing capability: 256 случайных бит, in-memory, 5 минут, one-use, привязка live session/MAX token/device/expiry, максимум 64; передача только fragment и same-origin JSON. Переносит существующую MAX-cookie, не внешний допуск; оба клиента используют одну сессию, logout затронет оба. Не пересылать link. Native photo permission: 20 минут, in-memory, one-use до отправки кода, cancel serialized. При prepared ESIA state используется только строгая проверка state; отдельный photo flow без caller state доверяет реальной MAX code validation, не подменяет успех. Ограничение: custom scheme не даёт эксклюзивного владения, другой установленный обработчик может получить ссылку. Native не сохраняет callbacks на диск/в логи, не отключает TLS, не запрашивает чужие entitlements. IPA download за существующим внешним допуском. Без автоматической мутации профиля; настоящий photo flow ещё не проверен.


## 15.10.2026 — standalone native0.4 / export
Новый capability-protected /api/native/pair/export потребляет прежний one-use256bit ticket и экспортирует только MAX token/device/UA/storage для владельческого transfer. Экспорт исключает список хранилищ, cookies, секреты доступа, биометрический токен ID и параметры OAuth. Ticket possession является отдельным ограниченным credential delegation (5min); same-origin/Host/лимиты сохранены, никакие значения не логируются. Rotation/MAX revocation/device/session expiry отменяют ticket. Native Token local file encrypted AES-CBC+HMAC с Keychain key/complete OS protection; отдельный IDtoken currentSet biometry+passcodeSet и scopedMAX/device. Источник server passkey не импортируется, PIN recovery native explicit. Native bridge main-frame origin/port only, page response nonce, fixed upstream/path/methods, no redirects, response size cap. URL-shape report не содержит values. API responses не объявляются ID success по HTTP200. Callback state strict; generic photo callback accepts source-confirmed Komet shape under explicit20min intent, code actualMAX validation; startapp resolves89 only8250447. Native/photo physical E2E ещё нужны. HTTPS max.ru cannot be claimed; scheme recipients undefined with competing apps. Original runtime page/trusted MAX scripts are a security dependency. Глобальный ingress/сертификаты/volumes не изменяются.

