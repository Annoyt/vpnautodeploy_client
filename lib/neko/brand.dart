import 'package:intl/intl.dart';

const nekoBotUrl = 'https://t.me/neko_vpnbot';
const nekoUpstreamRepository = 'chen08209/FlClash';

/// GPL-3.0 section 5(a): a modified work carries a notice with the date.
const nekoModifiedOn = '2026-10-10';

/// Texts that name the fork live here, not in `arb/`: upstream rewrites its
/// translations often, and every one of those merges would conflict.
bool get _isRu => Intl.getCurrentLocale().startsWith('ru');

String get nekoUpdateTitle => _isRu ? _updateTitleRu : _updateTitleEn;

String get nekoUpdateText => _isRu ? _updateTextRu : _updateTextEn;

String get nekoOpenLink => _isRu ? 'Открыть' : 'Open';

String get nekoSosTitle => _isRu ? 'Не подключается' : 'Cannot connect';

String get nekoMultipathTitle =>
    _isRu ? 'Две сети сразу' : 'Two networks at once';

String get nekoMultipathOff => _isRu ? 'Выключено' : 'Off';

String get nekoMultipathFailover => _isRu ? 'Резерв' : 'Backup';

String get nekoMultipathDistribute =>
    _isRu ? 'Сложить скорость' : 'Combine speed';

String get nekoMultipathFooter => _isRu ? _multipathRu : _multipathEn;

const _multipathRu =
    'Wi-Fi и мобильный интернет вместе. «Резерв»: если в Wi-Fi пропал '
    'интернет, соединения сразу идут через мобильный. «Сложить скорость»: '
    'соединения раскладываются по обеим сетям. Второй телефон с другим '
    'оператором: включите на нём точку доступа и подключитесь к ней, а '
    'мобильный интернет здесь оставьте включённым. Тратит мобильный трафик '
    'и заряд.';

const _multipathEn =
    'Wi-Fi and mobile data together. Backup: when the Wi-Fi loses the '
    'internet, connections move to mobile data at once. Combine speed: '
    'connections are spread over both networks. A second phone on another '
    'carrier: turn on its hotspot, join it, and keep mobile data on here. '
    'Uses mobile data and battery.';

String get nekoNetstatSection =>
    _isRu ? 'Диагностика сети' : 'Network diagnostics';

String get nekoNetstatTitle =>
    _isRu ? 'Помогать искать блокировки' : 'Help find the blocks';

String get nekoNetstatSubtitle => _isRu
    ? 'При обрыве отправлять номер вышки и район'
    : 'With a drop, send the cell tower and the area';

String get nekoNetstatDenied => _isRu
    ? 'Без доступа к точному местоположению вышку не узнать'
    : 'Without precise location the cell tower stays unknown';

String get nekoNetstatFooter => _isRu ? _netstatRu : _netstatEn;

const _netstatRu =
    'Пока VPN включён, приложение раз в 10 минут проверяет, работает ли он и '
    'открываются ли российские сайты напрямую, и через VPN сообщает сервису '
    'тип сети, оператора и уровень сигнала. Подписку и IP-адрес сервис не '
    'хранит. Номер вышки и район уходят только с этим переключателем и только '
    'при обрыве.';

const _netstatEn =
    'While the VPN is on, the app checks every 10 minutes whether it works '
    'and whether Russian sites open directly, and tells the service, through '
    'the VPN, the network type, the carrier and the signal level. The service '
    'keeps neither your subscription nor your IP address. The cell tower and '
    'the area go only with this switch on, and only with a drop.';

String get nekoSosSubtitle => _isRu ? _sosSubtitleRu : _sosSubtitleEn;

String get nekoSosIntro => _isRu ? _sosIntroRu : _sosIntroEn;

String get nekoSosSend => _isRu ? 'Отправить SOS' : 'Send SOS';

String get nekoSosReported => _isRu ? _sosReportedRu : _sosReportedEn;

String get nekoSosRepeat => _isRu ? _sosRepeatRu : _sosRepeatEn;

String get nekoSosEmergency => _isRu ? _sosEmergencyRu : _sosEmergencyEn;

String get nekoSosEmergencyHint => _isRu ? _sosHintRu : _sosHintEn;

String get nekoSosFailed => _isRu ? _sosFailedRu : _sosFailedEn;

String get nekoSosNoProfile => _isRu ? _sosNoProfileRu : _sosNoProfileEn;

String get nekoSosBot => _isRu ? 'Написать боту' : 'Message the bot';

String get nekoSosCopy => _isRu ? 'Скопировать отчёт' : 'Copy the report';

String get nekoSosCopied => _isRu ? 'Отчёт скопирован' : 'Report copied';

const _sosSubtitleRu = 'Сообщить в поддержку и узнать, что работает';

const _sosSubtitleEn = 'Tell support and see what works';

const _sosIntroRu =
    'Отправим в поддержку то, что видит приложение, и покажем, что у '
    'сервиса работает прямо сейчас.';

const _sosIntroEn =
    'We send support what the app sees and show what works on our side '
    'right now.';

const _sosReportedRu = 'Поддержка получила сообщение. Сейчас у сервиса:';

const _sosReportedEn = 'Support got your message. Right now:';

const _sosRepeatRu = 'Сообщение уже отправлено недавно. Сейчас у сервиса:';

const _sosRepeatEn = 'You sent one a few minutes ago. Right now:';

const _sosEmergencyRu = 'Добавить аварийный профиль';

const _sosEmergencyEn = 'Add the emergency profile';

const _sosHintRu = 'Серверы через CDN первыми, DNS через туннель';

const _sosHintEn = 'CDN servers first, DNS through the tunnel';

const _sosFailedRu =
    'Не удалось связаться с сервисом. Напишите боту или скопируйте отчёт и '
    'отправьте его любым способом.';

const _sosFailedEn =
    'Could not reach the service. Message the bot, or copy the report and '
    'send it any way you can.';

const _sosNoProfileRu =
    'В приложении нет подписки NekoVPN. Добавьте её кнопкой «Открыть в '
    'NekoVPN» в боте.';

const _sosNoProfileEn =
    'There is no NekoVPN subscription in the app. Add it with the «Open in '
    'NekoVPN» button in the bot.';

const _updateTitleRu = 'Нужно обновить NekoVPN';

const _updateTitleEn = 'Please update NekoVPN';

const _updateTextRu =
    'Эта версия NekoVPN устарела и может перестать подключаться. Скачайте '
    'новую и установите поверх: профили и настройки сохранятся.';

const _updateTextEn =
    'This version of NekoVPN is outdated and may stop connecting. Download '
    'the new one and install it over this one: profiles and settings stay.';

/// An upstream text about the app that names FlClash, naming NekoVPN. The
/// core's file keeps its name, FlClashCore.exe.
String nekoBranded(String text) =>
    text.replaceAll(RegExp('FlClash(?!Core)'), 'NekoVPN');

String get nekoBasedOnTitle => _isRu ? 'На основе FlClash' : 'Based on FlClash';

String get nekoDescription => _isRu ? _descriptionRu : _descriptionEn;

String get nekoDisclaimerDesc => _isRu ? _disclaimerDescRu : _disclaimerDescEn;

String get nekoPrivacyContent => _isRu ? _privacyRu : _privacyEn;

const _descriptionRu =
    'Клиент сервиса NekoVPN. Изменённая версия FlClash, изменения от '
    '$nekoModifiedOn. Лицензия GPL-3.0, исходный код открыт.';

const _descriptionEn =
    'The NekoVPN client. A modified version of FlClash, changed on '
    '$nekoModifiedOn. Licensed under GPL-3.0, the source code is open.';

const _disclaimerDescRu =
    'Перед использованием NekoVPN, изменённой версии FlClash (далее — '
    '«Программа»), внимательно прочитайте это заявление и убедитесь, что '
    'понимаете его полностью. Нажимая «Согласен», вы подтверждаете, что '
    'прочитали, поняли и принимаете все приведённые ниже условия. Если вы не '
    'согласны, нажмите «Выход» и прекратите использование Программы.';

const _disclaimerDescEn =
    'Before using NekoVPN, a modified version of FlClash ("the Software"), '
    'please read this statement carefully and make sure you understand all of '
    'it. Tapping "Agree" means you have read, understood, and accept every '
    'term below. If you do not agree, tap "Exit" and stop using the Software.';

const _privacyRu =
    'Программа не собирает и не отправляет адреса ваших подписок, сведения об '
    'узлах, содержимое конфигураций, посещённые сайты, записи о подключениях, '
    'содержимое трафика и журналы. Эти данные хранятся только на вашем '
    'устройстве.\n\n'
    'Программа обращается к сети только при использовании соответствующих '
    'функций: загружает указанный вами адрес подписки при обновлении профиля '
    'и обращается к GitHub при проверке обновлений.\n\n'
    'NekoVPN не содержит сервисов статистики и отчётов о сбоях. QR-коды '
    'распознаются на устройстве открытой библиотекой zxing-cpp, без '
    'сервисов Google.';

const _privacyEn =
    'The Software does not collect or upload your subscription URLs, node '
    'details, configuration content, visited websites, connection records, '
    'traffic content, or logs. This data stays on your device.\n\n'
    'The Software only reaches the network when you use a feature that needs '
    'it: fetching the subscription URL you provided when updating a profile, '
    'and contacting GitHub when checking for updates.\n\n'
    'NekoVPN includes no analytics or crash reporting service. QR codes are '
    'read on the device by the open-source zxing-cpp library, with no Google '
    'service.';

String get nekoGatewayTitle =>
    _isRu ? 'Шлюз для соседа' : 'Gateway for a neighbour';

String get nekoGatewaySubtitle => _isRu
    ? 'Раздать свой интернет или выйти через соседний телефон'
    : 'Share your network or go out through a nearby phone';

String get nekoGatewayIntro => _isRu ? _gatewayIntroRu : _gatewayIntroEn;

const _gatewayIntroRu =
    'Телефон без своего интернета может выходить через этот: по общему '
    'Wi-Fi или через точку доступа этого телефона. VPN у каждого свой, со '
    'своим ключом. Этот телефон передаёт зашифрованные соединения соседа и '
    'не видит, что внутри. Российские сайты сосед открывает через интернет '
    'этого телефона напрямую.';

const _gatewayIntroEn =
    'A phone without internet of its own can go out through this one, over '
    'a shared Wi-Fi or this phone\'s hotspot. Each phone keeps its own VPN '
    'and key. This phone carries the neighbour\'s encrypted connections and '
    'does not see inside them. The neighbour opens Russian sites directly '
    'through this phone\'s internet.';

String get nekoGatewayShareSection =>
    _isRu ? 'Этот телефон раздаёт' : 'This phone shares';

String get nekoGatewayShare =>
    _isRu ? 'Раздавать соседу' : 'Share with a neighbour';

String get nekoGatewayShareSubtitle => _isRu
    ? 'Работает, пока включён VPN. Тратит трафик и заряд этого телефона.'
    : 'Works while the VPN is on. Uses this phone\'s data and battery.';

String get nekoGatewayShareHint => _isRu
    ? 'На втором телефоне: NekoVPN → Инструменты → Шлюз для соседа → '
          'Подключиться, и наведите камеру на код.'
    : 'On the other phone: NekoVPN → Tools → Gateway for a neighbour → '
          'Connect, and point the camera at the code.';

String get nekoGatewayNoNetwork => _isRu
    ? 'Нет сети, к которой может подключиться сосед: включите точку доступа '
          'или подключитесь к Wi-Fi.'
    : 'No network a neighbour can join: turn on the hotspot or join a Wi-Fi.';

String get nekoGatewayJoinSection => _isRu
    ? 'Этот телефон выходит через соседа'
    : 'This phone goes out '
          'through a neighbour';

String get nekoGatewayScan => _isRu ? 'Подключиться' : 'Connect';

String get nekoGatewayScanSubtitle => _isRu
    ? 'Отсканируйте код на телефоне, который раздаёт'
    : 'Scan the code on the sharing phone';

String get nekoGatewayJoined => _isRu
    ? 'Весь интернет этого телефона идёт через соседа'
    : 'All of this phone\'s traffic goes through the neighbour';

String get nekoGatewayLeave => _isRu ? 'Отключиться' : 'Disconnect';

String get nekoGatewayInvalidCode =>
    _isRu ? 'Это не код шлюза NekoVPN' : 'Not a NekoVPN gateway code';

String get nekoQuotaTitle => _isRu ? 'Трафик NekoVPN' : 'NekoVPN traffic';

String nekoQuotaDemo(int app, int other) => _isRu
    ? 'Демо: $app ГБ в месяц, потому что вы в NekoVPN. В других приложениях '
          '$other ГБ.'
    : 'Demo: $app GB a month, because you use NekoVPN. In other apps, '
          '$other GB.';

String nekoQuotaGrowing(int app) => _isRu
    ? 'Лимит вырастет до $app ГБ при следующем обновлении профиля.'
    : 'The allowance grows to $app GB at the next profile update.';

String nekoQuotaPaid(String date) =>
    _isRu ? 'Подписка до $date.' : 'Paid until $date.';

String nekoQuotaExpired(String date) =>
    _isRu ? 'Подписка закончилась $date.' : 'The subscription ended on $date.';

String get nekoQuotaRule => _isRu
    ? 'Учитывается ТОЛЬКО трафик вне РФ: российские сайты открываются '
          'напрямую и в лимит не входят.'
    : 'ONLY traffic outside Russia counts: Russian sites open directly and do '
          'not count.';

String get nekoQuotaReset =>
    _isRu ? 'Счётчик обнуляется 1-го числа.' : 'The counter resets on the 1st.';

String nekoQuotaHigh(int percent) => _isRu
    ? 'Использовано $percent% месячного трафика.'
    : 'You have used $percent% of this month\'s traffic.';

String get nekoQuotaOut => _isRu
    ? 'Трафик на этот месяц закончился, до 1-го числа.'
    : 'This month\'s traffic is used up until the 1st.';

String get nekoQuotaBuy => _isRu ? 'Купить подписку' : 'Buy a subscription';

String get nekoQuotaRenew => _isRu ? 'Продлить подписку' : 'Renew';

String get nekoNetworkMemoryTitle => _isRu
    ? 'Помнить сервер для каждой сети'
    : 'Remember the server per network';

String get nekoNetworkMemorySubtitle => _isRu
    ? 'В знакомой сети каскад сразу берёт сервер, который работал там в '
          'прошлый раз'
    : 'In a known network the cascade starts on the server that worked '
          'there last time';

/// The bot's answer to the app (contract D3): the button that adds a key it
/// has, or the new user's way to a demo.
const nekoBotAppUrl = '$nekoBotUrl?start=app';

/// Subjects the bot's mail intake reads (contract D4): a request for a
/// subscription goes to the admin, an SOS from a known address is answered
/// with the emergency subscription.
const nekoMailRequestSubject = 'NekoVPN: запрос подписки';
const nekoMailSosSubject = 'SOS NekoVPN';

String get nekoHomeTitle => _isRu ? 'Главная' : 'Home';

String get nekoSettingsTitle => _isRu ? 'Настройки' : 'Settings';

String get nekoRefreshSubscription =>
    _isRu ? 'Обновить подписку' : 'Refresh subscription';

String get nekoNoSubscription =>
    _isRu ? 'Подписки пока нет' : 'No subscription yet';

String get nekoAddSubscription =>
    _isRu ? 'Добавить подписку' : 'Add a subscription';

String nekoValidUntil(String date) => _isRu ? 'до $date' : 'until $date';

String nekoEndedOn(String date) =>
    _isRu ? 'Закончилась $date' : 'Ended on $date';

String nekoUsedOf(String used, String total) =>
    _isRu ? '$used из $total' : '$used of $total';

String get nekoDemo => _isRu ? 'Демо' : 'Demo';

String nekoServer(String name) => _isRu ? 'Сервер: $name' : 'Server: $name';

String get nekoAuto => _isRu ? 'Авто' : 'Auto';

String get nekoTopSpeed => _isRu ? 'Наибольшая скорость' : 'Top speed';

String get nekoNeedSubscription =>
    _isRu ? 'Нужна подписка' : 'You need a subscription';

String get nekoNeedSubscriptionText => _isRu
    ? 'Добавьте ссылку на подписку или попросите её у нашего бота — в '
          'Telegram или письмом.'
    : 'Add a subscription link, or ask our bot for one, in Telegram or by '
          'email.';

String get nekoRequestTelegram =>
    _isRu ? 'Отправить запрос в Telegram' : 'Ask in Telegram';

String get nekoRequestMail => _isRu ? 'Запросить письмом' : 'Ask by email';

String get nekoAddCardTitle =>
    _isRu ? 'Добавьте подписку' : 'Add your subscription';

String get nekoAddCardText => _isRu
    ? 'Ссылку на подписку присылает наш бот в Telegram.'
    : 'Our Telegram bot sends the subscription link.';

String get nekoPasteLink => _isRu ? 'Вставить ссылку' : 'Paste the link';

String get nekoScanQr => _isRu ? 'Сканировать QR' : 'Scan a QR code';

String get nekoOpenBot => _isRu ? 'Открыть бота' : 'Open the bot';

String get nekoVpnPromptNote => _isRu
    ? 'При первом включении Android спросит «Разрешить VPN?»'
    : 'The first time you connect, Android asks you to allow the VPN.';

String get nekoCannotConnect => _isRu ? 'Не подключается?' : 'Cannot connect?';

String get nekoCannotConnectSubtitle =>
    _isRu ? 'Помощь и отчёт в поддержку' : 'Help and a report to support';

String nekoSubscriptionRow(String name) =>
    _isRu ? 'Подписка: $name' : 'Subscription: $name';

String get nekoSubscriptionRowSubtitle => _isRu
    ? 'Выбрать другую или добавить — их может быть несколько'
    : 'Pick another or add one; there can be several';

String get nekoPasteFromClipboard =>
    _isRu ? 'Вставить из буфера' : 'Paste from the clipboard';

String get nekoAskBot => _isRu
    ? 'Попросить подписку в Telegram-боте'
    : 'Ask the Telegram bot for a subscription';

String get nekoAskMail =>
    _isRu ? 'Попросить подписку письмом' : 'Ask for a subscription by email';

String get nekoExitZone => _isRu ? 'Зона выхода' : 'Exit zone';

String get nekoSosMail =>
    _isRu ? 'Нет связи? Напишите письмом' : 'No connection? Write an email';

String get nekoSosMailSubtitle => _isRu
    ? 'Откроется почта с готовым письмом в поддержку'
    : 'Your mail app opens with a letter to support';

String get nekoBasicSection => _isRu ? 'Основное' : 'Basics';

String get nekoHelpSection => _isRu ? 'Помощь' : 'Help';

String get nekoExpertSection => _isRu ? 'Для опытных' : 'For experts';

String get nekoAdvancedMode => _isRu ? 'Расширенный режим' : 'Advanced mode';

String get nekoAdvancedModeSubtitle => _isRu
    ? 'Вкладки «Прокси» и «Профили», все настройки FlClash'
    : 'The Proxies and Profiles tabs, every FlClash setting';

String get nekoBypassApps => _isRu ? 'Приложения без VPN' : 'Apps without VPN';

String get nekoBypassAppsSubtitle => _isRu
    ? 'Сервисы из белых списков РФ идут мимо VPN'
    : 'Services on the Russian white lists go around the VPN';

String get nekoFullTunnel =>
    _isRu ? 'Все программы через VPN' : 'Every program through the VPN';

String get nekoFullTunnelSubtitle => _isRu
    ? 'Звонки и игры тоже. Windows один раз спросит разрешение'
    : 'Calls and games too. Windows asks for permission once';

String get nekoDesktopNote => _isRu
    ? 'Браузер и Telegram пойдут через VPN сразу. Для звонков и игр включите '
          '«$nekoFullTunnel» в настройках.'
    : 'The browser and Telegram go through the VPN at once. For calls and '
          'games turn on “$nekoFullTunnel” in Settings.';

String get nekoSetByService => _isRu ? 'Задано сервисом' : 'Set by the service';

String nekoPinnedAppsCount(int count) => _isRu
    ? 'Приложений сервиса всегда без VPN: $count'
    : 'Service apps always without VPN: $count';

String get nekoAboutSubtitle =>
    _isRu ? 'Версия, обновления, бот' : 'Version, updates, the bot';

String nekoCannotOpen(String target) =>
    _isRu ? 'Не получилось открыть: $target' : 'Could not open $target';

String get nekoPhoneCloseTitle =>
    _isRu ? 'Почему пропал VPN' : 'Why the VPN went off';

String nekoPhoneCloseWhen(String time, {String? day}) {
  if (_isRu) return day == null ? 'В $time' : '$day в $time';
  return day == null ? 'At $time' : 'On $day at $time';
}

/// Buttons of MIUI and HyperOS go by the names they have there.
String nekoPhoneCloseByClearAll(String when) => _isRu
    ? '$when кнопка «Очистить все» (×) в недавних приложениях закрыла '
          'NekoVPN, и VPN отключился.'
    : '$when the “Clear all” button (×) in recent apps closed NekoVPN, and '
          'the VPN went off.';

String nekoPhoneCloseBySwipe(String when) => _isRu
    ? '$when карточку NekoVPN смахнули из недавних приложений, и VPN '
          'отключился.'
    : '$when NekoVPN was swiped away from recent apps, and the VPN went off.';

String nekoPhoneCloseWithScreenOff(String when) => _isRu
    ? '$when телефон сам закрыл NekoVPN, пока экран был погашен: так он '
          'экономит батарею. VPN отключился.'
    : '$when the phone closed NekoVPN by itself while the screen was off, to '
          'save battery. The VPN went off.';

String get nekoPhoneCloseMain => _isRu ? 'Главное' : 'The main thing';

String get nekoPhoneCloseNoSwipe =>
    _isRu ? 'Не смахивайте NekoVPN' : 'Do not swipe NekoVPN away';

String get nekoPhoneCloseNoSwipeSubtitle => _isRu
    ? 'Смахнутую карточку телефон закрывает вместе с VPN, даже если '
          'приложение закреплено. Сворачивайте его кнопкой или жестом «Домой».'
    : 'The phone closes a swiped card with its VPN, even if the app is '
          'locked. Leave it with the Home button or gesture.';

String get nekoPhoneCloseLock => _isRu ? 'Закрепите NekoVPN' : 'Lock NekoVPN';

String get nekoPhoneCloseLockSubtitle => _isRu
    ? 'Безопасность → Настройки → Ускорение → Закрепленные приложения: '
          'включите NekoVPN'
    : 'Security → Settings → Boost speed → Lock apps: turn NekoVPN on';

String get nekoPhoneCloseSettings => _isRu
    ? 'Чтобы NekoVPN работал в фоне'
    : 'So NekoVPN keeps running in the background';

String get nekoPhoneCloseAutostart =>
    _isRu ? 'Разрешите автозапуск' : 'Allow autostart';

String get nekoPhoneCloseAutostartSubtitle =>
    _isRu ? 'Включите NekoVPN в списке' : 'Turn NekoVPN on in the list';

String get nekoPhoneCloseBattery =>
    _isRu ? 'Снимите ограничения батареи' : 'Lift the battery limits';

String get nekoPhoneCloseBatterySubtitle =>
    _isRu ? 'Выберите «Нет ограничений»' : 'Choose “No restrictions”';

String get nekoGotIt => _isRu ? 'Понятно' : 'Got it';
