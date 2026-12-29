# Проверки на ПК владельца — 12.10.2026, Lab ID 0.2.0

Windows, Docker Desktop 4.95.0 / Engine 29.8.2, Node 24.19.0 на ПК и Node 24 Alpine в Docker. Локальный npm отсутствует; npm-команды выполнялись в контейнере и test-этапе Dockerfile.

- npm ci, npm test (14/14), npm run check: успешно. Check охватывает все JS/MJS/TS в src/ и public/. Те же 14 тестов прошли через локальный node --test.
- docker build --target test, compose config, compose up --build -d: успешно. Финальный контейнер healthy, непривилегированный Node, без nginx, только 127.0.0.1:8787.
- ws обновлён до 8.22.0; npm audit --omit=dev в финальном контейнере: 0 известных уязвимостей. WebAuthn использует @simplewebauthn/server 14.0.3.
- Владелец реально подтвердил QR-вход и 2FA: op288/289/291 → passwordChallenge → op115 → LOGIN → op19 → op160. Пароль вводился в локальном UI.
- Оригинальный UI загрузился: «Создать QR», «Подробнее», «Паспорт», «СНИЛС», «ИНН», «ОМС». Наличие кнопок не доказывает наличие документов, выпуск профиля или действующий QR. Настоящие API config/security-status вернули HTTP200/status success; verify-photo — not_found.
- После пересборки, compose restart и compose down/up оригинальный ID снова загрузился без нового QR/OTP. Контрольная сумма зашифрованных записей и vault-key совпала до/после restart и down/up: сохранённый вход и устройство не менялись.
- Отдельный постоянный том lab-id-logs пережил down/up: остались события предыдущего процесса, корреляция запросов, тайминги и успешный op19 restore. Ротация: 4 MiB × 4 файла. Экспорт последних 2000 событий ограничен текущей авторизованной браузерной привязкой. /api/logs без входа: HTTP401.
- Исправлена гонка параллельного restore: запросы ждут op6/op19; старый socket не закрывает новый. Тест использует локальный синтетический WS.
- Маска телефона +7 (900) 000-00-00: вставка 8…, 7… и десяти цифр проверена с синтетическими номерами; неполная длина блокируется до сетевого запроса. Синтетический номер в UI не отправлялся.
- Телефонный вход пока недоступен для нашего origin. Первый реальный op17 владельца вернул captcha.validation-failed. В актуальном официальном WEB-коде подтверждены op224 {source:auth,identifier:phone} и captchaToken в op17. CAPTCHA на id.vk.ru отдаёт CSP frame-ancestors web.max.ru web-test.oneme.ru *.web-test.oneme.ru. Владелец подтвердил отказ iframe на localhost. В публичном JS найден parent.postMessage; поддержки opener не найдено. Теперь сервер проверяет эту политику и возвращает phone_auth_origin_not_allowed до op17. CSP не удалялся; CAPTCHA не проксировалась; Android не подменял WEB.
- Диагностика CAPTCHA: синтетический +70000000000, только op6/op224 и публичные ресурсы. SMS/op17 и изменения профиля в диагностике не выполнялись. Подписанные CAPTCHA URL не сохранялись. Evidence содержит только публичные статические ресурсы, безопасные заголовки и их хеши.
- WebAuthn реализован: регистрация/assertion, точные origin/RP ID, обязательные UP/UV, одноразовый challenge с TTL, счётчик, привязка к браузеру/операции, запрет параллельной проверки. ID-token лежит отдельно от SecureStorage внутри зашифрованного vault; его чтение/изменение/очистка требуют проверенного assertion. Прямой native bridge токен не выдаёт.
- Криптографические тесты с синтетическими EC-ключами: успешная регистрация/подпись, сохранение credential, token read/update/clear, отказы при неверных challenge/origin/RP/signature, отсутствующем UV, replay/stale counter и expiry. Реальные Windows Hello / iPhone WebAuthn, PIN/create-token/authorization/generate-qr не проверены. Тип биометрии unknown: WebAuthn не доказывает использование именно Face ID.
- Дополнены SPA-маршруты security/documents/nfc/pass/benefit; relative/absolute ESIA data_url нормализуются только /api/esia/v1/ → /api/esia/v2/. Реальный callback в этом запуске не выполнялся; старый callback не импортировался.

Агент не создавал/удалял ID-профиль и не запускал защищённый QR. Оригинальный prepareConnectDocuments удаляет профиль и локальные токены после явного действия владельца; это поведение не изменено, эффекты описаны в README.

Владелец предпочёл пока localhost и перенос на собственный сервер/домен после локального результата. 10.73.10.194:8787 недоступен телефону при loopback-публикации. Публикация не расширялась.

Остаются непроверенными: телефон/OTP после допустимой CAPTCHA, неверные OTP/2FA/cooldown на живом аккаунте, имя в списке устройств MAX, отзыв сессии/смена сети, matched-phone ESIA, выпуск/удаление профиля, ID-token/PIN/реальная биометрия, QR считывателем, Safari/Home Screen/HTTPS, автоматический возврат Госуслуг. Полную готовность replacement MAX не объявляем.

## Исторические проверки при передаче
Проверки исходной среды при передаче:

Среда: Node.js v24.19.0, Linux. Docker CLI / daemon / Docker Desktop недоступны. Исходный пользовательский ПК не управляется из этой среды.

- `npm ci --ignore-scripts --no-audit --no-fund`: успешно, 2 зависимости по lockfile.
- `npm run check`: успешно.
- `npm test`: 6 из 6, включая отдельный запуск настоящего локального HTTP-процесса и его перезапуск.
- Проверены wire frame encode/decode и отказ на неполный кадр.
- Проверено извлечение ERROR_PHONE_MISMATCH из startParam и подписанного initData.
- Проверены AES-GCM шифрование, isolation браузеров, expiry, сериализация save/logout, сохранение cookie/device после рестарта HTTP-процесса.
- Проверены Origin, Host и cross-site guards; запрещённые upstream origins/paths и asset traversal.
- Проверены PWA manifest и shell HTTP200.
- Проверено, что синтетические пароль/токен/код/callback/документ не остаются в логах.

Не запускались: Docker build/compose; real op17/18/115; native ID UI; создание ID; WebAuthn; QR; iPhone Safari/Home Screen; автоматический callback. Неизменённый оригинальный bundle загружается на runtime и может поменяться.

## Матрица для локального Codex

1. Docker compose config/build/health/logs/down/up/volume; внешний HTTPS при iPhone.
2. Номер, подтверждение кода, неверный код, повторный запрос, 2FA, неверный пароль, успешный login, session revoked.
3. Проверить Lab ID в устройствах MAX; reload/tab close/app restart/server/container restart.
4. Original UI boot, SPA back/refresh, bridge storage/key cleanup, signed launch и привязка deviceId.
5. Госуслуги: installed app и browser fallback, отказ/expired code/wrong state/double callback/PHONE_MISMATCH, затем matched-phone успех.
6. WebAuthn/PIN/token/QR только с настоящими серверными результатами; проверка user-verification отмены и replay rejection.
7. Home Screen PWA, storage boundaries Safari vs PWA, interrupted network, foreground restore, updates.

Записывать результаты с датой, типом устройства и версией приложения. Не включать авторизационные данные в evidence.


## Исправление открытия Госуслуг — 12.10.2026

По локальному lab-id-report.json владельца: неверный пароль 2FA вернул password2fa.wrong, последующий ввод принят; это реальная проверка отказа/повтора 2FA. При подключении документов официальный поток по действию владельца выполнил delete-profile (HTTP200/status success), затем create-esia-link (HTTP200/status success). После этого снова загрузился ID. Отчёт не содержит сырой ссылки Госуслуг или callback.

В публичном официальном bundle обработчик connect-documents вызывает openLink(url), затем closeApp() для entryPoint default. Старый bridge-host выполнял location.assign(externalUrl), затем location.assign('/'), отменяя внешний переход. Эта последовательность воспроизведена в VM с синтетической ссылкой, без сети и изменения профиля.

Исправлено: после инициированного внешнего перехода WebAppClose не переводит браузер на '/'; обычное закрытие сохраняет своё поведение. Добавлены обезличенные события external_open/external_denied/close_deferred/miniapp_close с таймингами через авторизованный same-origin endpoint. Они не содержат hostname/URL, signed query, callback или WebAppData. HTTPS/allowlist/запрет credentials и нестандартного порта сохранены.

npm ci, npm test (16/16) и npm run check выполнены; Docker test-этап прошёл. Добавлены регрессии open-link→close, обычного close, запрещённых адресов и отсутствия signed URL в telemetry. Реальное открытие страницы Госуслуг после этого исправления ещё требует нажатия владельцем. Агент не повторял delete-profile/create-esia-link и не вводил данные Госуслуг. Автоматический возврат в PWA не стал решённым от этого исправления.

## Подтверждение владельцем открытия Госуслуг после исправления

12.10.2026: владелец сообщил, что открытие заработало, и показал возврат браузера на max.ru/:current с externalCallback. Это подтверждает открытие внешнего потока и его возврат на официальный домен; не подтверждает успешную привязку ЕСИА, создание ID или обработку callback Lab ID. Адрес/код из скриншота не извлекались, не сохранялись и не отправлялись повторно. Ручной fallback в меню Lab ID остаётся доступным; автоматический возврат в свою PWA не реализован. Перенос на собственный HTTPS-домен сам по себе не меняет адрес возврата, выданный MAX.

## Реальная ручная обработка callback и выбор чистой PWA

12.10.2026: владелец подтвердил ручной возврат и показал оригинальный экран несовпадающих номеров. Обезличенный постоянный журнал подтверждает op105 cmd1 и esia.callback ERROR_PHONE_MISMATCH после нового launch. Это реальный отказ привязки, а не успешная привязка; code/startParam не подменялись. Сам callback повторно не отправлялся агентом. Создание ID после этого отказа не выполнялось.

Владелец выбрал чистую Safari PWA, без расширения браузера. Проверены доступный официальный API и браузерные ограничения; разрешённый механизм автовозврата нашему origin не найден. Поллинг data_url может проверять результат, но способность завершить linking без callback не доказана. Детали и первичные источники — CALLBACK_OPTIONS.md. Код приложения и публикация порта в этом исследовании не менялись.

## Открытие Госуслуг отдельно от PWA — 12.10.2026

По просьбе владельца bridge openLink теперь сохраняет оригинальный ID/PWA и показывает диалог с обычной пользовательской ссылкой target=_blank, rel=noopener noreferrer, referrerpolicy=no-referrer. Если адрес принадлежит Госуслугам, кнопка называется «Открыть Госуслуги в браузере». Для других разрешённых адресов — «Открыть страницу в браузере». Последующий native close не закрывает PWA. Подписанный внешний URL держится только в памяти текущей страницы/в href; не записывается в storage или журнал.

Открытие требует явного нажатия этой ссылки после получения результата API: это позволяет браузеру обработать user gesture и не терять страницу из-за блокировки автоматического popup. В диалоге остаются инструкции и password-поле для ручной вставки свежего callback. При успешной обработке href/временная ссылка очищаются; отправка формы защищена от двойного нажатия.

Проверено: npm ci, npm test (17/17), npm run check, Docker test stage. Дополнительно в локальном синтетическом browser fixture обычная кнопка действительно открыла новую вкладку www.gosuslugi.ru с заголовком портала; исходная вкладка localhost:9891 осталась открытой и показала поле возврата. Это был публичный портал, без ESIA login, SMS и операций с ID-профилем. Проверены target/rel, отложенный DOM boot, normal close, forbidden destinations и отсутствие URL в telemetry. Preview-сервер не входит в runtime.

Остаётся проверить на iPhone/Home Screen, какой именно browser surface откроет Safari/iOS и будет ли адресная строка доступна в этой конфигурации. Веб-приложение не обещает принудительно выбрать системный Safari из произвольного WebView или запретить OS universal-link переход в установленное приложение. Реальный новый ESIA flow после этой правки агент не запускал: оригинальное подключение может удалять профиль. Автовозврат не заявляется — ссылка копируется владельцем вручную.

## UX/UI аудит и обновление дизайна — 12.10.2026

Обновлены собственные экраны входа, QR/OTP/2FA, меню и ручной возврат. Текстовая плашка заменена авторским знаком Lab ID; единый графитовый/мятный стиль, адаптивные отступы, фокус, ошибки и загрузка. Добавлены favicon SVG/PNG/ICO, Apple 180, PWA 192/512 и отдельная maskable-иконка. Брендовые metadata подключены также к официальному HTML; сам интерфейс цифрового ID не перерисовывался.

npm ci (audit: 0), npm test (17/17), npm run check и Docker test stage успешны. HTTP-тест дополнен проверкой доступности и PNG-размеров иконок. docker compose config и up --build -d --wait успешны, контейнер healthy на 127.0.0.1:8787. Рабочая страница входа после reload показала новый дизайн и favicon-ссылки.

Браузер: собственный вход на настольной/мобильной ширине; синтетические OTP/cooldown/2FA/error/QR, меню на 1280×720, 390×844 и длинный диалог на 320×568; Escape и возврат фокуса. Превью не вызывает MAX, не отправляет SMS и не меняет профиль. Новую реальную ESIA-привязку агент не запускал. iPhone Home Screen, реальная экранная клавиатура и обновление установленной PWA-иконки не проверены. Подробности и снимки — DESIGN_AUDIT.md.

## Аудит безопасности и вход на одном телефоне — 13.10.2026

Исправлены возможная утечка коротких code/error/console-key значений, отсутствие лимитов/защиты от concurrent auth, session cookie fixation/expiry/parallel loading, ESIA state из HTTP200 failed и бессрочный replayable state, отсутствие CSP/frame guards, unbounded upstream body/cache, необработанное исключение malformed URL. Docker: read-only root FS, tmpfs, квоты памяти/CPU/PID; data/log volumes и loopback сохранены.

Phone flow теперь сначала делает WEB op17, а op224 только по настоящему captcha.validation-failed. Успех и policy-checked fallback проверены синтетически, живые SMS/OTP не запрашивались. Для одного телефона добавлена кнопка оригинальной max.ru/:auth-ссылки из QR; same-origin /api/me подхватывает активную QR-попытку/2FA после возврата. Ограничение CAPTCHA чужого origin и автоматический возврат ESIA не объявляются решёнными.

npm ci завершён (audit 0); Docker npm test 25/25, npm run check. Отдельно проверены публичные Komet commit 1ae07312b2d0c6d667a3760ac41f20f3d9891463 и Apple association MAX. Работа конкретного iPhone/native MAX и официального UI с новым CSP ещё не подтверждена. Windows Computer Use остановил UI-проверку из-за отсутствующей поддержки URL policy в текущем Firefox; обход не выполнялся. Превью остановлено.

Полный отчёт, границы проверки и остаточные архитектурные риски — SECURITY_AUDIT_2026-10-13.md. Вход/профиль владельца не менялся, старый callback не использовался. Промежуточные локальные тесты в sandbox упирались в доступ к temp/локальному WS; окончательные запуски выполнены с нужным доступом и завершённым npm ci.

Финальный runtime после пересборки: healthy, 127.0.0.1:8787; фактически ReadonlyRootfs=true, Memory=805306368, PidsLimit=128. Публичный HTTP smoke: shell/app.js/retry.js/health 200, CSP/X-Frame-Options присутствуют, новая кнопка MAX и закрытый по умолчанию QR fallback доставляются. Проверка выполнена без авторизации/SMS. Итоговый локальный запуск также 25/25; синтаксис проверен.

## Подготовка серверного архива — 13.10.2026

Целевой домен владельца: id.pixdev.ru. Добавлены production Compose override, внешние nginx TLS/bootstrap/snippet, DEPLOY.md и сборщик ZIP по allowlist с SHA256/manifest. Nginx не включён в runtime приложения. Не переносились cookies, encrypted records, ключи, logs, node_modules, .env, сертификаты и пароли; на новом origin потребуется первый вход.

Nginx 1.30.5: оба vhost прошли nginx -t; изолированные HTTPS-прогоны с синтетическим backend проверили Basic Auth, Host/Origin, отсутствие Authorization на backend, Secure cookie/HSTS, закрытые paths и редактированное access logging. Проверка с настоящим Node выявила async proxy return без await: отсутствие входа давало generic 500; исправлено и добавлена регрессия 401/login_required. Node/npm test 25/25 в Docker, npm run check; npm ci audit 0. Подробности — deploy/VALIDATION.md. DNS/публичный сертификат/сервер и iPhone владельца здесь не проверялись.

При финальной подготовке внешнего ingress /upstream/ также перестал создавать анонимные сессии для неизвестной/отсутствующей cookie. Nginx отсекает отсутствующую cookie до Node, а подлинность/токен проверяет сам Node. Добавлены регрессии отсутствия Set-Cookie и новых vault записей. Это не отменяет общий rate budget/ограничения личного сервиса и не является DDoS-защитой.

## Пакет v2: допуск устройства вместо nginx Basic Auth — 13.10.2026

По предпочтению владельца Basic Auth заменён встроенным доступом Lab ID с scrypt-паролем, подписанной HttpOnly/Secure cookie на 90 дней и продлением. HTTPS всегда требует допуска; localhost по умолчанию работает как раньше. Серверная CLI-настройка отделена от публичного UI. При отсутствии настройки приватные API закрыты, MAX-сессии не создаются; публичны только форма/статические ресурсы/минимальные status и health. Смена пароля отзывает допуски, сохраняя vault/device.

27/27 синтетических тестов и check; production/base Compose config; реальный nginx HTTPS + пустой Node storage: вход/неверный пароль/Origin, две Secure cookies, один HSTS, logs/upstream закрыты, закрытие доступа. Никаких владельческих SMS/MAX/ESIA действий. Реальное Safari/PWA подключение не проверялось. Подробности текущего пакета: deploy/VALIDATION.md. Старое описание Basic Auth выше относится к предыдущему архиву.

## Пакет v3: passkey, создание фото и возврат — 13.10.2026

Отчёт владельца прочитан только для диагностики, без импорта callback/токенов. В нём успешные real register/authenticate/update проверки WebAuthn, create-token и authorization/status success. Наблюдается повторная цепочка authenticate → clear-token → store-token; разрешение native photo link ранее отклонялось адаптером. Отчёт не доказывает реальный считываемый QR, тип Face ID или созданное фото.

Исправления: live серверный допуск на 30 секунд для максимум clear+replacement после UV, чтение по свежему assertion; клиентская очередь/дедупликация; точный официальный photo deep link с кнопкой повтора и отдельным install fallback; кнопка BackButton через официальный bridge, без history.back() на login. Реальный Safari после исправлений ещё требует проверки владельцем. Тесты синтетические, не отправляют SMS, не создают/удаляют ID и не используют прошлый ESIA callback.

### Установка v3 на сервер владельца — 13.10.2026

По прямому поручению владельца обновлены только runtime src/public/tests в /opt/id_lab на указанном им SSH-сервере. Пароль не сохранён в файлах проекта. До обновления сохранены кодовый tar-backup и прежний Docker image lab-id-rollback:before-v3 в /opt/id_lab-backups (архив кода не содержит data volume). ZIP SHA256 и все manifest file hashes проверены до записи.

На сервере выполнены production compose config, Docker test stage (npm test/check), deploy/start.sh с ожиданием healthy. Локальный финальный test stage: 33/33 и check. Runtime healthy, 127.0.0.1:8787; public HTTPS /health 200, guest /api/me 401, /sw.js v7. В runtime подтверждены точный фото-link, BackButton event и followupWrite.

Контрольная сумма всех обычных файлов /etc/nginx до/после совпала. Публичный сертификат сохранил прежний fingerprint (доверенный wildcard Let's Encrypt); nginx/сертификаты/маршрутизация и другие сервисы не менялись. Две vault-записи, vault-key и конфигурация допуска .access.json сохранены; сравнение числа записей и хешей key/access до/после успешно. Сами значения и имена vault-файлов не выводились.

Не проводились на владельческом аккаунте: автоматический WebAuthn/переход фото/создание фото/ID delete/create/ESIA callback/QR. Улучшения повторных prompts и выхода из «Ещё» после установки ещё требуют проверки владельцем в Safari PWA. Системный swipe Safari не перехватывается; используется кнопка BackButton официального приложения.

Совместимость v3.1: завершённая follow-up запись выдаётся только новому клиенту с followup:true; этот флаг не даёт полномочий без server-verified grant. Старая открытая вкладка получает прежний challenge/API контракт до перезапуска. Регрессия включена в 33 теста. Финальный ZIP v3.1 проверен и содержит только исходники.


Финальная установка v3.1 завершена: на сервере test stage 33/33 и check, runtime healthy. Повторное сравнение key/access/count с исходным baseline успешно; /etc/nginx checksum не изменился. Public HTTPS health200/guest me401 проверены после финального restart. Резервные копии v2/v3 и прежний runtime image сохранены на сервере; глобальная очистка Docker не выполнялась.

## 14.10.2026 — v4: мобильная компоновка и управление ключом

Нижние Back/Menu помещены в отдельную область; root оригинального UI ограничен доступной высотой, safe areas/visual viewport/клавиатура учитываются. Native status bar задан black-translucent, фон страницы/темы синхронизируется; реальный эффект зависит от iOS и установки PWA. Длинные документы не уменьшаются до нечитаемого размера. В синтетическом iframe 390×844 измерено отсутствие пересечения app/dock (оба граничных значения 780 px). Меню/форма восстановления проверены через in-app browser; screenshot menu-v4-synthetic.png содержит только макет, без личных документов/QR. Реальный iPhone с обновлённой компоновкой ещё требует проверки.

36 тестов и check: криптографическая замена ключа/UV/expiry/одноразовость/save rollback; HTTP management с синтетической MAX-записью без upstream connections; неверный пароль оставляет старый ключ; удаление сохраняет MAX token/device; отмена ESIA сериализована и локальна; UI отмены фото/отсутствие paste prompt; анонимная версия Apple-touch-icon доступна без Set-Cookie. npm ci audit0. Native ключи/реальные profile/photo/ESIA не менялись тестами.

Публичная прежняя Apple-иконка на сервере проверена: PNG совпадает с проектным asset. В v4 используется отдельное имя apple-touch-icon-v4.png и sizes180, также есть precomposed fallback. Старый установленный ярлык iOS может сохранить предыдущую иконку: автоматическое обновление уже установленного Web Clip не заявляется.


Финальная установка v4 на сервере владельца: проверены ZIP/SHA256/manifest, обновлены только src/public/tests в /opt/id_lab. Production Compose config и test stage (36/36, check), deploy/start.sh с ожиданием healthy успешны. Резервная копия кода и lab-id-rollback:before-v4 сохранены. Сравнение количества vault записей и key/access digest до/после успешно; /etc/nginx checksum и публичный TLS fingerprint прежние. Public health200, guest me401, новая Apple-иконка200/PNG180 с тем же project hash, страница access содержит versioned sizes180 link. Исходники владельческого ID/profile и native ключи не менялись тестами.


## 14.10.2026 — v5: проверка возврата с фото

Отчёт владельца прочитан как данные, старые callback не отправлялись. Свежая диагностическая сессия на сервере получила security-status success/token_level lite с совпадающим device_id и digital-id-verify-photo lite_valid без photo. Локальной photo::digitalId нет. Это подтверждает отсутствие передачи фото в эту сессию Lab ID, но не устанавливает, почему Госуслуги показывают существующий ID. Вход в рабочий native MAX владелец не проверяет из-за риска изменения привязки.

Публичный официальный bundle index-BWZj5Kvz.js (версия 1.38.0) проверен: createPhoto открывает gosuslugi://trustedphoto/create и закрывает миниапп; verifyIdentity различает lite_valid/photo_created/valid/device_mismatch. Только photo_created с данными photo запускает официальный upgrade flow. Hash-запросы и create/delete/update-token при диагностике не выполнялись.

Кнопка «Я вернулся» теперь явно проверяет свежий ответ API без photo_hash; lite_valid не вызывает бессмысленный reload и показывает отсутствие фото. Отдельная «Проверить фото ID» доступна из меню даже после потери transient UI. Только photo_created с фото либо valid с локальной копией предлагает переход в официальный ID; дальнейшие PIN/upgrade действия остаются в оригинальном UI. Ожидание сохраняется при reload в sessionStorage, отмена очищает его. Автоматический callback чужого max.ru не реализован и не заявляется.

Фото/подпись/credential/document values не отдаются из диагностического endpoint и не журналируются. Добавлены фиксированные статусы verify-photo и action mapping для читаемого отчёта. Профиль, device_id, MAX token, PIN и passkey не меняются этой проверкой. Реальное получение фото владельца остаётся нерешённым; сообщение «ID уже есть» не является успехом передачи фото.

Установка v5 завершена на сервере: архив SHA256/manifest проверены в отдельном stage; npm ci (audit0), npm test 39/39 и npm run check прошли в изолированном Docker без томов владельца. Production compose config и deploy/start.sh успешны, контейнер healthy и опубликован только на 127.0.0.1:8787. Code-backup и rollback image before-v5 сохранены. Изменены 51 src/public/tests файлы; nginx/compose/секреты не копировались. /etc/nginx checksum совпал до/после, vault count3 и key/access digest совпали. Public HTTPS health200 с обычной проверкой TLS и guest photo endpoint401 подтверждены с ПК. В runtime подтверждены endpoint и новые сообщения/menu action.

Локальный Docker Desktop недоступен; полный запуск тестов внутри Windows sandbox дал ограничения EPERM на rename временных файлов и loopback, поэтому полная проверка выполнена в серверном Docker. Локальные десять targeted photo/UI tests и check прошли. Публичный curl из самого сервера всё ещё зависит от его сетевого/TLS пути; настройки общего ingress не изменялись.

Дополнительный повторный live photo probe после установки был отклонён автоматической проверкой одобрения из-за использования всех активных vault-сессий и возможного влияния на upstream состояние/лимиты; запрос не выполнялся и обход не применялся. После отказа проверены только health, guest authorization, файлы конфигурации и агрегаты key/access/count, без расшифровки и без повторного MAX-запроса. Реальная новая кнопка/передача фото в Safari требует действия владельца; наличие фото в Lab ID не заявляется.

## 14.10.2026 — уточнение после подтверждённого фото владельца

Новый скриншот Госуслуг показывает «Фото подтверждено» и кнопку «Продолжить в MAX». Это подтверждает фото в Госуслугах, но не передачу callback в Lab ID. Новый отчёт: 18:05:51Z официальный boot verify-photo -> lite_valid; 18:05:56Z переход в приложение Госуслуги; 18:06:42Z и 18:06:50Z ручные photo.checked -> not_found/hasPhoto false. После перехода отсутствует externalCallback105 в сессии Lab ID. Удаление профиля нашим приложением в этом интервале не зафиксировано; причина смены статуса на backend неизвестна.

Публичный официальный web bundle web.max.ru/_app/immutable/chunks/Cdo8IOYe.js проверен без авторизации: hli передаёт URL в opcode105, затем открывает miniapp с botId и возвращённым startParam/entryPoint externalCallback. Свежий запуск/опрос verify-photo не заменяет этот шаг. Komet main lib/core/links/deep_link_service.dart и lib/backend/modules/webapp.dart подтверждают обработку native external callback и новый launch. Эти источники не доказывают точный тип/state конкретного фото-callback владельца; расширять type/state allowlist по предположению нельзя.

v5 не решила получение фото, а только сообщила backend status. Новая передача фото ещё не реализована. Запросов к активным vault-сессиям не выполнялось в этой диагностике. Старые ссылки не импортировались, настройки ingress/профиль/ключи не менялись. Возможность получить свежую ссылку с кнопки завершения в iOS выясняется у владельца; ссылку в чат не запрашиваем.

Дополнительная проверка 14.10, после уточнения времени: вложенный отчёт заканчивается 18:07:37Z, скриншот меню 21:11 MSK позже него. По разрешённому SSH прочитан только редактированный persistent audit log с фильтром correlation/time, без vault, токенов и upstream запросов. В 18:09:34Z и 18:10:24Z зафиксированы DELETE delete-profile success в официальном повторном connect-documents flow; в 18:10:17Z и 18:10:46Z ESIA callbacks NO_ERROR_CODE; далее verify-photo lite_valid и пять photo.checked lite_valid без фото в 18:10:58–18:11:29Z. Это не фото-callback success; NO_ERROR_CODE документов не доказывает upgrade/передачу фото. Диагностика этого запуска не выполняла удаление/создание профиля.

Владелец подтвердил: удержание кнопки завершения фото не предлагает копирования/браузера. Попытка по Apple TN3155 выбрать Safari через neutral max.ru/:current link в Notes не помогла — завершение снова открывает MAX. Сама neutral HTTPS ссылка подтверждена публичным AASA max.ru (NOT /, /*); неизвестно, использует ли Госуслуги HTTPS universal link или custom max scheme при фактическом завершении. Вариант Notes не выдавать за рабочий. Для существующего native-photo flow свежая ссылка завершения в PWA недоступна; способ исправления передачи фото в чистой Safari PWA не найден. Никаких изменений runtime/ingress/профиля в этом запуске не установлено; остаётся v5 с диагностикой, без заявления о работающем фото.

## 14.10.2026 — native v6
Собран unsigned arm64 IPA (iOS 16.4+) локальным Linux/Docker compiler, проверены Mach-O/Info/plist/иконки/отсутствие подписи. Финальные synthetic tests 45/45, check, local compose config/up healthy. iPhone installation/pairing/WebAuthn/native photo callback/upgrade остаются непроверенными. Детали: ios/NATIVE_VALIDATION.md.


Native v6-final установлен в /opt/id_lab: server stage 45/45 + check, compose config/up --wait healthy, loopback8787. nginx/key/access/count baseline до/после совпал (3 записи), runtime code/image rollback сохранены. Публичный HTTPS health с ПК 200 с нормальной TLS-проверкой; guest IPA303access. Серверный hairpin HTTPS по-прежнему выдаёт self-signed сертификат, ingress не изменялся. Нет аутентифицированных owner E2E/native photo tests.


## 15.10.2026 — native0.4 / backendv7 deployed
Прямой iPhone transport/локальное хранилище/LA и WKoriginalUI собраны на ноуте. Native protocol GNUstep 28 golden/malformed + 3000 random inputs, callback/applink/redaction; bridge5/5; backend46/46/check/npmci. Local compose healthy. Production отдельный Node stage46/46/check, manifest/SHA checked, code/image rollback сохранён, только src/public/tests обновлены. Public HTTPS health200 без обходаTLS; guestIPA303access; invalidticket export/finish400. nginx tree/key/access/count(3) до/после совпали. Final IPA0.4 SHA442805219907ab4833aea5caaa7f09ed4645eb5fef33f3ffc78f5cdec008ae50. Реальные native Face ID/Keychain/OTP/QR/PIN/restore/photo E2E непроверены; тесты не отправлялиSMS и не менялиowner profile. Unknown actual URL изстарой0.3 остаётся неизвестным; источники поддерживают2 callback patterns, новая версия экспортирует безопасную структуру.

# 15.10.2026 — native0.4.1, исправление входа

Реальный отчёт владельца опроверг готовность входа0.4.0: перенос сохраняет запись, затем ответ LOGIN19 отвергается декодером. Точный payload отсутствует; повторно старые credentials/callback не использовались. Числовые ключи воспроизводимо отвергаются старым декодером и принимаются новым. Отдельно подтверждён владельцем обрыв QR после возврата из MAX; исправлено переподключение, polling в фоне запрещён. Подробности и границы проверки — ios/NATIVE_VALIDATION.md. Никаких удалений/пересоздания ID не выполнялось.

## 15.10.2026 — native0.5.0

Свежий owner report0.4.1 подтвердил успешный restore19/launch160 и original UI; photo return не дошёл до105 из-за local rejection. Исправлен слишком короткий return/startParam budget, добавлены безопасные длины/этапы и operation/status диагностика. UIKit shell заменён вкладками/отдельными настройками/edge back; оригинальные документы не перерисованы. Compile/large synthetic protocol/bridge6/backend46/check прошли на ноутбуке; реальный photo upgrade и UIKit UX на iPhone требуют повторной owner проверки. Подробности: ios/NATIVE_VALIDATION.md.


## 15.10.2026 — native 1.0

Владелец подтвердил рабочее фото в оригинальном ID 0.5 и выбрал завершение native1.0 с удалением production. Обработка MAX/хранилище/биометрия на телефоне; ID UI остаётся официальным WKWebView. Проверки/ограничения новой поставки: ios/NATIVE_VALIDATION.md и ios/SECURITY-1.0.md. Старые матрицы выше описывают предыдущие этапы PWA и не являются перечнем возможностей текущей версии.


## 15.10.2026 — native 1.1.0

Добавлены опциональная нативная карточка и автоответчик при входе. Новый код и ограничения проверки описаны в ios/RELEASE-1.1.md. Production не используется.


## Native 1.1.1

Отчёт владельца 1.1.0 и скриншоты подтвердили неработающую нативную карточку/404/повтор onboarding. Исправлены SDK-envelope, storage persistence и memory-router navigation. Native testing details: ios/RELEASE-1.1.1.md; нового физического E2E пока нет.
