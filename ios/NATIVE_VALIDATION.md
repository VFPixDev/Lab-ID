# 1.2.4 — 16.10.2026

[RELEASE-1.2.4.md](RELEASE-1.2.4.md): убран фиксированный QR background cap 25 секунд, раздельные причины iOS/deadline; отдельный экран настройки, без ослабления profile binding; native одноразовое подтверждение до delete-profile с cancel/abort/page guards. PASS: 105 flow, 113 policy, 247 layout, protocol 29 + 3000 malformed/25 QR cases/delete endpoint, 46 основных, 34 bridge/storage/navigation, npm check/audit, arm64 -Werror/IPA verification, compose config. Физический iPhone grant/expiration, UIKit consent и реальные операции ID 1.2.4 не выполнялись. Живой вход/restore подтверждены владельцем на 1.2.3, а не этой новой сборкой.

# 1.2.3 — 16.10.2026

## Подтверждение владельца по отчёту 1.2.3 — 16.10.2026

Подробности: [разбор 167 событий](../docs/NATIVE_REPORT_REVIEW_1.2.3.md). Реально подтверждены: QR login после 11 секунд фона (289 confirmed → 291 → 19), последующая авторизация/нативная выдача QR и восстановление сохранённого входа после 22 секунд фона. Не подтверждены: 2FA, проверка считывателем, подтверждённое фото/high-профиль, произвольно долгий фон. Первый QR остановлен через 25 секунд auth budget; три неудачных открытия карточки обусловлены отсутствующим локальным timestamp при совпавшем deviceId. Затем оригинальный сценарий подключения удалил прежний профиль, выполнил create-esia-link; после create-token stamp совпал. Журнал не фиксирует нажатие кнопки. Нельзя считать одно принятие105 доказательством ESIA. В конце фото отсутствовало, verify-photo=lite_valid. Код/IPA в этом разборе не менялись.

[RELEASE-1.2.3.md](RELEASE-1.2.3.md): отчёт 1.2.2 доказал клиентский rejected после четырёх успешных проверок, в том числе без background. Исправлен разбор отсутствующего/неизвестного loginAvailable; 25 новых wire/parser/flow сценариев PASS. Остальные 87 login, 93 policy, 247 layout, protocol 29 + 3000, 46 основных + 23 JS, npm check/audit, arm64 -Werror/IPA verification и compose config PASS. Схема нового квадратного login QR просмотрена; физический UIKit/iPhone E2E и transport-lifecycle/pong на телефоне не проверены.

# 1.2.2 — 16.10.2026

[RELEASE-1.2.2.md](RELEASE-1.2.2.md): QR-вход после фона. Локально PASS: 87 login flow assertions, 93 policy, 247 layout; 46 основных + 23 JS; protocol 29 + 3000 malformed; arm64 -Werror/IPA verification. Физический background-task grant iOS и реальный вход друга 1.2.2 ещё не проверены. Отчёт 1.2.1 показывает отказ старого QR после принудительного закрытия/нового sessionInit, не успешный вход.

# 1.2.1 — 16.10.2026

Текущий кандидат: [RELEASE-1.2.1.md](RELEASE-1.2.1.md). PASS: общая нативная C-геометрия — 247 assertions; native policy — 93; JS — 23; основные — 46; протокол — 29 + 3000 malformed. Arm64 -Werror / IPA validation: PASS. Схема из реального C-модуля просмотрена, однако физического UIKit/iPhone прогона 1.2.1 не было. Портрет слева, имя MAX справа — последнее уточнение владельца.

# 1.2.0 — 16.10.2026

Текущий кандидат: [RELEASE-1.2.md](RELEASE-1.2.md). 46 основных + 23 JS теста, 82 policy assertions, 29 protocol vectors + 3000 malformed inputs: PASS. Arm64 IPA compile/verification: PASS. Физический E2E 1.2.0, native layout/brightness/Gosuslugi и новые live pong/reconnect пока не выполнены; детали и ограничения в release.

# iOS 0.3.0 — проверка 14.10.2026

Владелец разрешил нативную оболочку и самостоятельно подписывает IPA. PWA поддерживается параллельно.

## Выполнено

- Локальный Windows/Docker: Theos, patched SDK 16.5, Objective-C ARC, arm64, -Werror, minimum iOS 16.4. Xcode/macOS/Apple signing не использовались.
- Проверены ZIP CRC, Payload, Info.plist, schemes labid/max, настоящий Mach-O arm64 executable, iOS platform/minimum, публичные frameworks, PNG 120/180. LC_CODE_SIGNATURE, embedded.mobileprovision, _CodeSignature отсутствуют. Отчёт: ios/build/IPA-VALIDATION.json.
- IPA: 25331 bytes; SHA256 660b36405c5aa0577d1c6757bb477f2f84f7aa551875229a02689b636f17a59b.
- Docker test stage: 45/45 synthetic tests и npm run check; npm ci из lockfile в base stage. Local compose config и up --build --wait: healthy. Реальные SMS/ESIA callbacks/мутации профиля не выполнялись.
- Pairing: one-use/expiry/revocation/same-origin, сохранение device ID/record. Внешний допуск не копируется.
- Callback: type=4, scheme/host/path/query, prepared ESIA state без downgrade, expiry, startParam business error, one-use photo permission, cancel/concurrency, network failure сохраняет вход.
- IPA download закрыт прежним внешним допуском. Бинарник не содержит секретов владельца.
- Production /opt/id_lab: отдельно stage test 45/45 + check; runtime compose config/up --wait, healthy, только 127.0.0.1:8787. Обновлены только src/public/tests; прежние image/code rollback сохранены. SHA256 nginx tree, vault-key, .access.json и число записей (3) совпали до/после. Собственный compiler на production не установлен.
- С ПК публичный HTTPS /health 200 без обхода TLS; guest IPA 303 /access. Серверный loopback: /api/me, native/photo/start и native/callback 401, invalid pairing finish 400, native-pair shell 200. Развёрнутый IPA SHA совпал. Hairpin HTTPS из самого gateway по-прежнему возвращает self-signed certificate; ingress не менялся, внешний HTTPS проверен с ПК.

## Не проверено на iPhone

Подпись/установка ESign, UI/иконка, Safari cookies после завершения процесса, pairing из PWA, физический UV/passkey, выбор max://, фактический photo callback и официальный upgrade/photo/PIN/QR. Сборка не доказывает получение фото.

SFSafariViewController оставляет системную панель браузера. Источники: [Apple](https://developer.apple.com/documentation/safariservices/sfsafariviewcontroller), [Apple DTS о website passkeys](https://developer.apple.com/forums/thread/771848), [Apple о custom schemes](https://developer.apple.com/documentation/xcode/defining-a-custom-url-scheme-for-your-app). При нескольких обработчиках max:// выбор не гарантирован.

## Production build incident

Первая компиляция на production столкнулась с нехваткой диска при распаковке SDK image. Runtime оставался healthy. Автоматическая проверка отклонила повторную сборку на почти полном сервере; она не выполнена. Сборка перенесена на ПК с 290 ГБ свободно. Удалены только image/cache этой попытки по проверенным IDs; shared caches/другие images/volumes/ingress сохранены. Перед backend deploy свободно 2,4 ГБ, runtime healthy.

## 15.10.2026 — 0.4.0 standalone
Оболочка переписана на UIKit/WKWebView + прямой NSURLSession MAX transport. Server нужен только для one-use credential transfer из прежней PWA. Face ID через LA + биометрически защищённый Keychain item, scoped по MAX token/device. Native encrypted record atomic/AES-CBC/HMAC/OS file protection. Policy для callback сохраняет строгий документный state; photo externalCallback соответствует Komet без type=4, отдельный startapp route требует op89 contact8250447. Нативный URL shape logging безопасный. Проверены 46 backend synthetic tests/check/ci, 5 native bridge tests, GNUstep execution 28 golden/malformed frames + 3000 random malformed inputs, callback/applink policies и redaction. Final unsigned IPA проверяет public WebKit/LocalAuthentication/Security frameworks, отсутствие SafariServices и LC signature. Все Native Face ID/Keychain/OTP/QR/PIN/restore/фото E2E на iPhone ещё не проверены; старые 0.3 cookie/phone tests этого не доказывают. Никаких реальных SMS, кодов владельца или profile API requests в тестах не было. Сборка только на ноуте.


Final0.4 IPA: 78734bytes, SHA256442805219907ab4833aea5caaa7f09ed4645eb5fef33f3ffc78f5cdec008ae50. Backend v7 production healthy, 46tests/check, nginx/key/access/count unchanged, runtime localhost8787. Public HTTPS health200, guestIPA303, invalidexport400. SDK компиляция исключительно локальная. Рабочие тома сохранены, rollback runtime/source before-v7-native находится /opt/id_lab-backups. Installation/actual callbacks/FaceID всё ещё требует owner iPhone.

# 15.10.2026 — исправление 0.4.1 после отчёта владельца

Публикация0.4.1: SHA256 IPA `2e9689941179445cd60a012d298fef197e5c74bf301381d1b8b6857c1cc9757a`, 82385 bytes. На сервер передан только готовый IPA. Read-only rootfs запретил docker cp; запрет сохранён. Поверх прежнего runtime image собран слой только COPY готового IPA, затем compose up --no-build --wait с неизменёнными томами. SDK/компилятор/server dependencies не устанавливались. Host public IPA также обновлён для будущих сборок. Rollback image lab-id-rollback:before-native041-ipa и предыдущий IPA сохранены. Контроль nginx tree и описаний mounts до/после совпал; контейнер healthy/loopback8787, гостевой download303, публичный HTTPS health200 с обычной TLS-проверкой. Аутентифицированные native E2E не выполнялись.

Отчёт native0.4.0: native.imported успешно, handshake6 успешно; каждое восстановление19 обрывается max.invalid_frame. Значения ответов и причина разбора в старом отчёте отсутствуют, поэтому точный тип поля в реальном ответе19 установить по нему нельзя. Наличие сохранённого токена не доказывает успешное восстановление. Пользователь подтвердил: QR отображается, ошибка возникает после перехода в MAX и возврата. Между ответом288 и ошибкой нет запросов289; старый код закрывал сокет в фоне и проверял QR без reconnect.

Синтетический ответ19 с числовыми ключами: **оригинальный декодер из архива 0.4.0** отклоняет первый regression vector; исправленный принимает его. Новый decoder также сохраняет неизвестные MessagePack extensions непрозрачно, не трактуя их как подтверждение входа. LabParseDetailed журналирует только wire/body length, cmd/seq/opcode, compression, stage и allowlisted reason. Ни кадры, ни payload, ни URL не записываются.

Проверки на ноутбуке: новый протокол 29 golden/malformed vectors + opaque extension + QR allowlist/TTL + safe diagnostics + 3000 malformed random inputs; WebView bridge5/5; npm ci, backend46/46, npm run check. Публичный неавторизованный probe6/288 подтвердил HTTPS max.ru/:auth/<redacted>, ttl в миллисекундах (~120000), pollingInterval5000. QR URL/trackId не печатались и не сохранялись. SMS, подтверждение входа и команды профиля этим probe не выполнялись.

IPA0.4.1 собрана локальным Docker cross compiler на ноутбуке, не на сервере: arm64, iOS16.4+, Bundle ID ru.pixdev.labid, unsigned/no provisioning, public frameworks. Проверена структура Mach-O/plist/иконки/CRC. Реальные восстановление19, QR→MAX→LabID, 2FA, Face ID/PIN, фото и callback в этой версии **ещё не проверены на iPhone**. Исправление известной несовместимости декодера не выдавать за доказательство конкретного поля, вызвавшего старый invalid_frame.

# 15.10.2026 — native0.5.0, фото-возврат и новая оболочка

Финальная IPA:101103 bytes, SHA256 `63708f3a0217345b6bd1a5a8991302e8b65adaa10af16cd55f5075fc22e487e8`. В production установлен только слой COPY готового IPA поверх прежнего runtime; исходный host public IPA обновлён для будущих сборок. Compose healthy, только127.0.0.1:8787; public HTTPS health200 с обычной TLS-проверкой, guest download303. Описания mounts и hash дерева nginx до/после совпали. SDK/компилятор/настройки ingress не переносились. Rollback image `lab-id-rollback:before-native050-ipa` и предыдущий IPA сохранены. При долгом фоне URL возврата ждёт локальной разблокировки только в памяти; таймер блокировки сбрасывается после обычного возврата, чтобы не запускать новую проверку по старому timestamp.

Новый отчёт владельца (2), version0.4.1: 09:45:18Z MAX6/19/160 success, id.launch; показ оригинальной страницы подтверждён скриншотами. Protected token remove/update записаны в09:45:25Z; это не проверка считывателем QR и не photo success. 09:45:32Z native.photo_started, 09:46:22Z return_shape unrecognized и invalid_callback; запроса105 нет. Старый LinkShape имеет единственный такой guard: nil URL или absoluteString.length>20000. Реальный точный размер/поля в том отчёте отсутствуют. Объект NSURL из application:openURL указывает на превышение старого предела, а не на ошибку входа.

Исправлены budgets для активного photo callback и возвращённого startParam до4MiB; документный type4/state flow не ослаблен. Редактированная диагностика даже для over-budget содержит длину. Все реальные photo URL остаются только в памяти; код/фото/token/state/requestURL не экспортируются. Synthetic callbacks длиной20001/262144/3145728 проходят photo policy и frame105 roundtrip, общий runtime LabCallbackLaunch также сохраняет большой startParam после разбора ответа105; strict-doc большие URL отвергает. >4MiB/duplicate query/множество query/чужие hosts/неверный botId/нестроковый param не проходят. Публичный Komet snapshot обрабатывает полный callback и запускает ID с полученным startParam, не обрезая его до16k.

UIKit: настоящий UITabBarController, настройки UITableViewController, edge swipe с официальным back-visibility guard и VoiceOver action, прокрутка auth form/keyboard, фоновая privacy cover на всё окно, короткие неблокирующие ошибки. Фон status area и tabbar берётся из временных одноточечных краевых полос WKWebView; снимки/цвета не попадают в отчёт или файл. HTML design-preview проверен визуально в локальном браузере, без данных владельца и имитации QR. Это не рендер нативного UIKit на iPhone.

Локальные проверки: arm64 cross compile с -Werror/public UIKit+WebKit+LA+QuartzCore, plist/CRC/Mach-O/unsigned validation. GNUstep29 golden/malformed+large photo budget/opaque extension/QR rules/redaction/3000 random inputs; bridge6/6 включая coalesced surface events без DOM values и pending promises; npm ci, backend46/46/check. Docker registry временно не разрешал DNS; GNUstep тесты выполнены в уже имеющемся тестовом image через read-only mount/run-protocol.sh. SDK/компилятор на production не переносились.

Остаются непроверенными: свежий реальный photo callback105→160→verify-photo с фото, новая нативная навигация/динамическая заливка/настройки и блокировка на iPhone, скан действительности QR. Сборка/синтетические тесты не объявляются доказательством этих сценариев.


# 15.10.2026 — 1.0.0

Владелец подтвердил «всё работает» и прислал оригинальный ID с фото после 0.5.0. Это подтверждение живого фото flow предыдущей версии; команды профиля/старый callback в этой проверке не повторялись. Новый запрос: релиз 1.0, privacy cover/иконки вкладок/безопасность и удаление собственного сервера.

1.0: исправлен privacy Auto Layout на всё окно; иконки без подписей с VoiceOver labels. Cold-start owner authentication, сохранение требования разблокировки после отмены/короткого повторного фона, аннулирование устаревших LA результатов. Исходный API URL проверяется до нормализации Foundation; encoded control/path traversal тесты входят в общий реальный код LabAllowedAPI. Пустой/невалидный JSON XHR даёт null с исходным HTTP status; revision guard исключает ответ отменённого запроса после reopen. PWA transfer/server endpoint и labid scheme удалены; BundleID/Keychain account/формат record сохранены.

Проверки на ноутбуке: npm ci, backend46/46, npm run check; npm audit --omit=dev: 0 vulnerabilities. Bridge8/8, в том числе пустой JSON и запоздалый ответ abort/reopen. GNUstep:29 vectors,3000 random malformed frames, large photo/startParam, strict state, QR TTL/allowlist, redaction и API policies. Первый новый negative test выявил нормализацию %00 в Foundation/GNUstep; guard перенесён на исходную строку до NSURL, повторная регрессия проходит. Compose config, up --build -d, healthy и local /health200 выполнены. Production для компиляции не использовался.

IPA 1.0.0/build5:103084 bytes, SHA256 b8cc19bcb6662680bfe1e1360c42d78623da7b0538e3871c30e8fefcc08c2cfe. Cross compile -Werror; arm64/public frameworks/iOS16.4/plist/CRC/иконки120/180/unsigned/no provisioning. Проверено отсутствие id.pixdev.ru/pairing-export в binary и NSAllowsArbitraryLoads. Финальный IPA находится в dist/LabID-1.0.0-unsigned.ipa.

Границы: UIKit runtime, новый privacy cover/cold-start/LA lifecycle и обновление поверх приложения 1.0 на физическом iPhone не проверялись сборщиком. 0.5 фото подтверждено владельцем, новая версия не объявляется отдельным физическим E2E. QR reader validity, OTP/CAPTCHA, смена enrollment/подписанта и конкуренция обработчиков max:// остаются непроверенными. Аудит: SECURITY-1.0.md; снятие production: SERVER-DECOMMISSION-1.0.md.


## 15.10.2026 — 1.1.0

Нативная карточка по утверждённому концепту, выбор оригинала, настройки защиты и opt-in автоответчик. Точная матрица проверок/ограничения: [RELEASE-1.1.md](RELEASE-1.1.md). Новый физический E2E не выполнен; реальные сообщения не отправлялись.


## 1.1.1 — фактический отказ 1.1.0

Owner report (3) опроверг готовность новой карточки: security-status success → card_failed без auth/QR. Оболочка SDK {data,timestamp,ttl}, неверное пространство фото/snapshot и HTTP-навигация в memory-router исправлены. Прежний парсер воспроизвёл FAIL на synthetic SDK data, текущий PASS. Детали/границы: RELEASE-1.1.1.md. Физический новый E2E ещё не выполнен.
