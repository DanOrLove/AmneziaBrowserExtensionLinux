<div align="center">
  <img src="docs/assets/banner.png" alt="Amnezia Browser VPN для Linux — VPN только для браузера, без root и системных маршрутов" width="100%">
  <br><br>
  <a href="https://github.com/DanOrLove/AmneziaBrowserExtensionLinux"><img src="https://img.shields.io/badge/platform-Linux%20x86__64%20%2F%20arm64-B8F36B?style=for-the-badge&labelColor=101216&color=B8F36B&logo=linux&logoColor=B8F36B" alt="Платформа: Linux x86_64 / arm64"></a>
  <a href="#требования"><img src="https://img.shields.io/badge/browsers-Chromium%20%7C%20Chrome%20%7C%20Edge%20%7C%20Brave-B8F36B?style=for-the-badge&labelColor=101216&color=B8F36B&logo=googlechrome&logoColor=B8F36B" alt="Браузеры: Chromium, Chrome, Edge, Brave, Vivaldi"></a>
  <a href="#как-это-работает"><img src="https://img.shields.io/badge/tunnel-AmneziaWG%20%2F%20WireGuard-B8F36B?style=for-the-badge&labelColor=101216&color=B8F36B" alt="Туннель: AmneziaWG / WireGuard"></a>
  <a href="#безопасность-и-ограничения"><img src="https://img.shields.io/badge/status-early%20prototype-B8F36B?style=for-the-badge&labelColor=101216&color=B8F36B" alt="Статус: early prototype"></a>
</div>

<h1 align="center">Amnezia Browser VPN для Linux</h1>

<p align="center"><b>VPN только для браузера. Без root и системных маршрутов.</b><br>
Расширение для браузеров на Chromium и локальный Native Messaging host: AmneziaWG в userspace, SOCKS5 на loopback.<br>
Системный трафик Linux и остальные приложения не меняются.</p>

<p align="center">
  <a href="#быстрый-старт">Быстрый старт</a> ·
  <a href="#возможности">Возможности</a> ·
  <a href="#как-это-работает">Как это работает</a> ·
  <a href="#безопасность-и-ограничения">Безопасность</a> ·
  <a href="#другие-платформы">Другие платформы</a> ·
  <a href="#english">English</a>
</p>

## Что это

Amnezia Browser VPN — расширение для браузеров на Chromium и локальный компонент для Linux. Расширение отправляет трафик браузера в локальный SOCKS5-прокси, а тот — в userspace-туннель AmneziaWG. Без системного TUN-интерфейса, прав администратора и системных маршрутов: VPN получает только браузер.

<table>
  <tr>
    <td width="33%" valign="top">
      <h3>Только браузер</h3>
      <p>Chrome, Chromium, Edge, Brave и Vivaldi ходят через туннель. Остальные приложения — нет.</p>
    </td>
    <td width="33%" valign="top">
      <h3>Без root</h3>
      <p>Компонент и расширение живут в <code>$XDG_DATA_HOME</code>, Native Messaging регистрируется в <code>$XDG_CONFIG_HOME</code>. <code>sudo</code> не нужен.</p>
    </td>
    <td width="33%" valign="top">
      <h3>Без системных маршрутов</h3>
      <p>Маршруты Linux не меняются. Терминал, мессенджеры и фоновые сервисы работают напрямую.</p>
    </td>
  </tr>
</table>

## Возможности

- **Импорт и профили.** Загрузите `.conf` AmneziaWG/WireGuard или вставьте текст, задайте имя и сохраните. Профилей может быть несколько: их можно выбирать и удалять.
- **Подключение из окна расширения.** Одна кнопка запускает локальный туннель и переключает прокси браузера; отключение возвращает прежние настройки.
- **Весь веб-трафик браузера — в туннеле.** Chrome, Chromium, Edge, Brave и Vivaldi используют локальный SOCKS5, за которым стоит userspace AmneziaWG.
- **Свободный порт выбирается сам.** Host берёт 1080, затем 1081 и далее и сообщает порт расширению, поэтому занятый порт не блокирует подключение. Ручной порт — `AMNEZIA_PROXY_PORT`.
- **Система остаётся как была.** Маршруты Linux и трафик других приложений не меняются; системный прокси не перенастраивается.
- **WebRTC не обходит туннель.** Пока VPN подключён, расширение блокирует WebRTC UDP, который не может пройти через SOCKS5.
- **Установка одной командой.** Установщик проверяет систему, сам скачивает Go, собирает host, регистрирует Native Messaging и печатает ID расширения. Права администратора не нужны.

## Чем отличается от обычного VPN

| | Amnezia Browser VPN | Системный VPN (типично) |
|---|---|---|
| Трафик всей системы | **не меняется** | перенаправляется целиком |
| Права администратора | **не нужны** | обычно нужны для TUN и маршрутов |
| Другие приложения | работают напрямую | идут через VPN |
| UDP | **не туннелируется**, WebRTC UDP блокируется | обычно туннелируется |
| Установка | один скрипт для текущего пользователя, всё в XDG | системный установщик или служба |
| Охват | только браузеры на Chromium | вся система |

Это сравнение модели работы, а не качества шифрования: внутри туннеля используется AmneziaWG. Если нужен VPN для всей системы, этот проект не заменяет системный клиент.

## Быстрый старт

Из корня распакованного архива:

```sh
chmod +x ./install.sh && ./install.sh
```

Один запуск проверяет Linux и архитектуру, скачивает Go 1.25+ (около 150 МБ вместе с модулями), собирает host, регистрирует Native Messaging и открывает страницу расширений. Права администратора не нужны, журнал пишется в `~/.local/share/AmneziaBrowserVPN/install.log`.

<details>
<summary><b>Пошаговая установка и все флаги</b></summary>

### 1. Скачайте и распакуйте репозиторий

Скачайте ZIP этого репозитория и распакуйте в любую папку. Исходники нужны только для установки: после неё host и расширение работают из `~/.local/share/AmneziaBrowserVPN`.

### 2. Запустите установщик

```sh
chmod +x ./install.sh
./install.sh
```

Что делает один запуск:

- проверяет Linux и архитектуру (x86_64/amd64, aarch64/arm64);
- проверяет доступ в интернет (`nc -z go.dev 443`, при отсутствии `nc` — через `/dev/tcp`);
- находит Go 1.25+ (`--go` → `~/.local/share/AmneziaBrowserVPN/tools/go/bin/go` → `PATH`) или скачивает официальную сборку с go.dev и сверяет её SHA-256;
- скачивает Go-модули (если `proxy.golang.org` недоступен, пробует зеркала);
- собирает `native/AmneziaBrowserVpnHost` для текущей архитектуры и проверяет `--version`;
- останавливает ранее запущенный туннель, чтобы заменить файлы;
- копирует host и расширение в `~/.local/share/AmneziaBrowserVPN`;
- регистрирует Native Messaging для найденных браузеров на Chromium (Chrome, Chrome for Testing, Chrome Beta/Dev/Unstable, Chromium, Edge, Brave, Vivaldi);
- печатает ID расширения, копирует путь к папке `extension` в буфер обмена (`wl-copy`/`xclip`/`xsel`) и открывает страницу расширений.

Для первой установки нужны `bash`, `tar`, `uname`, `awk` и `curl` или `wget`. `nc` и утилиты буфера обмена опциональны.

Параметры:

| Флаг | Действие |
|---|---|
| `--auto-load` | открыть браузер сразу с расширением (`--load-extension`); если браузер уже запущен, флаг не сработает |
| `--skip-browser` | не открывать браузер |
| `--go /path/to/go` | использовать указанный Go 1.25+ вместо поиска и скачивания |
| `--goproxy https://goproxy.io,direct` | задать свой `GOPROXY` для загрузки модулей |
| `--fresh-go` | скачать Go заново, даже если подходящая версия уже есть |
| `--offline` | не обращаться к интернету; Go и модули должны быть уже скачаны |
| `--skip-build` | не собирать, использовать существующий `native/AmneziaBrowserVpnHost` (отладка и тесты) |
| `--uninstall` | то же, что `./uninstall.sh` |
| `-h`, `--help` | справка |

Отдельные шаги по-прежнему доступны:

```sh
bash ./native/build.sh
bash ./native/install.sh          # host install
bash ./native/install.sh --uninstall
```

### 3. Подключите расширение в браузере

Chrome не устанавливает сторонние CRX без политики или публикации в Chrome Web Store, поэтому это единственный ручной шаг:

1. Откройте `chrome://extensions` (или `edge://extensions`, `brave://extensions`, `vivaldi://extensions`).
2. Включите **Режим разработчика**.
3. Нажмите **Загрузить распакованное расширение** и выберите `~/.local/share/AmneziaBrowserVPN/extension` (путь уже в буфере обмена — `Ctrl+V`).
4. Подтвердите разрешения расширения для прокси, настроек приватности и Native Messaging.

### 4. Перезапустите браузер

Если браузер был открыт во время установки, перезапустите его. Папку с исходным кодом после установки можно удалить: host и расширение работают из `~/.local/share/AmneziaBrowserVPN`.

</details>

## Как это работает

```mermaid
flowchart LR
  B["Браузер<br/>Chrome · Chromium · Edge · Brave · Vivaldi"]
  P["SOCKS5<br/>127.0.0.1:1080+"]
  H["Native Messaging host"]
  W["AmneziaWG<br/>userspace, без root"]
  V["VPN-сервер<br/>WireGuard UDP"]
  O["Другие приложения Linux"]
  N["Интернет"]

  B -->|"HTTP/HTTPS, TCP CONNECT"| P
  P --> H
  H --> W
  W -->|"UDP"| V
  O -->|"обычный маршрут"| N
```

1. Расширение проверяет, что прокси и WebRTC контролирует именно оно, а не политика или другое расширение.
2. Host разбирает конфиг, при необходимости разрешает доменное имя Endpoint в IP, выбирает свободный порт и запускает дочерний процесс `proxy`. Пара `PID PORT` пишется в `~/.config/AmneziaBrowserVPN/proxy.pid`.
3. `amneziawg-go` создаёт userspace-стек (`netstack`) с адресами, DNS и MTU из конфига. TUN-устройство, `/dev/net/tun` и root не нужны.
4. SOCKS5 принимает только TCP CONNECT. Браузер отправляет HTTP/HTTPS в `127.0.0.1`, host открывает соединение внутри туннеля, и пакеты уходят на VPN-сервер по UDP.
5. Остальные приложения не знают о прокси и продолжают использовать системный маршрут. При отключении расширение сначала останавливает туннель, затем восстанавливает прежние настройки прокси и WebRTC.

## Требования

- Linux на x86_64/amd64 или aarch64/arm64.
- Chromium, Google Chrome, Microsoft Edge, Brave или Vivaldi из стандартного системного пакета.
- Интернет при первой установке: установщик сам скачивает Go и Go-модули (около 150 МБ). Заранее ставить Go не нужно; требуется версия 1.25+.
- Конфиг AmneziaWG в формате WireGuard INI (`[Interface]`, `[Peer]`).
- Для первой установки — `bash`, `tar`, `uname`, `awk` и `curl` или `wget`. `nc` и `wl-copy`/`xclip`/`xsel` опциональны.

Установка выполняется для текущего пользователя без прав администратора: компонент и расширение размещаются в `$XDG_DATA_HOME/AmneziaBrowserVPN` (по умолчанию `~/.local/share/AmneziaBrowserVPN`), а Native Messaging регистрируется в `$XDG_CONFIG_HOME` (по умолчанию `~/.config`). Изолированные Snap/Flatpak-пакеты браузеров Native Messaging не поддерживают.

## Использование

1. Нажмите значок **Amnezia Browser VPN** на панели расширений.
2. В разделе **Добавить конфиг** выберите `.conf`-файл или вставьте текст профиля. Укажите название и нажмите **Сохранить конфиг**.
3. Выберите профиль и нажмите **Подключить**.
4. Откройте сайт в браузере. AmneziaWG выполняет рукопожатие при первом сетевом запросе; запуск локального прокси сам по себе ещё не доказывает доступность VPN-сервера.
5. Проверьте внешний IP в браузере до и после подключения. Другие приложения Linux должны продолжать использовать обычное соединение.
6. Для отключения нажмите **Отключить VPN**: расширение остановит туннель и восстановит прежние настройки прокси и WebRTC.

### Обновление

Повторно запустите `./install.sh` — установщик пересоберёт host, обновит файлы и перезапишет регистрацию Native Messaging. Затем перезагрузите расширение на странице расширений или перезапустите браузер. Профили хранятся в локальном хранилище браузера и при обновлении не теряются; при удалении расширения они могут исчезнуть, поэтому держите исходные `.conf` отдельно.

### Удаление

```sh
./uninstall.sh              # с подтверждением
./uninstall.sh --force      # без подтверждения
./uninstall.sh --keep-data  # оставить журнал и рабочие данные
```

Скрипт удаления останавливает туннель, снимает регистрацию Native Messaging, удаляет собранный `native/AmneziaBrowserVpnHost`, папку `~/.local/share/AmneziaBrowserVPN` (с журналом и скачанным Go) и `~/.config/AmneziaBrowserVPN`. Расширение, подключённое через «Загрузить распакованное», нужно удалить на странице расширений браузера.

## Безопасность и ограничения

> [!WARNING]
> Это ранний прототип. Сборка, разбор конфигов и регистрация Native Messaging покрыты автоматическими проверками, но туннель ещё требует подтверждения на реальных дистрибутивах Linux и пакетах браузеров. Не полагайтесь на него как на единственный канал приватности.

> [!NOTE]
> SOCKS5-мост передаёт только TCP CONNECT. UDP-приложения и QUIC не туннелируются. Расширение блокирует WebRTC UDP без прокси, но остальной UDP-трафик не поддерживается.

> [!IMPORTANT]
> Профили в `chrome.storage.local` и временный `active.conf` содержат приватный ключ в открытом виде для вашего пользователя Linux. Не публикуйте конфиги и удаляйте рабочую папку данных, когда программа больше не нужна.

- Успешный запуск означает, что локальный прокси слушает порт. Проверяйте соединение запросом из браузера и сравнением внешнего IP.
- `DNS` в конфиге должен содержать IP-адреса DNS-серверов; если поле отсутствует, внутри туннеля используется `1.1.1.1`.
- Анонимный SOCKS5 слушает только loopback (`127.0.0.1`). Расширение настраивает прокси Chromium; системный прокси Linux и другие программы не перенаправляются.
- Используйте профиль, которым вы вправе пользоваться, и проверяйте подключение на своей системе до повседневного использования.
- Для соединения нужен рабочий VPN-сервер и валидный конфиг. Проект не предоставляет серверы, подписки и учётные записи.

## Устранение неполадок

<details>
<summary><b>Диагностика: host, Go, порт, конфиг, Snap/Flatpak</b></summary>

- **«Native host has exited» / компонент не найден:** повторите `./install.sh` и перезапустите браузер. Проверить регистрацию: `cat ~/.config/google-chrome/NativeMessagingHosts/com.amnezia.browser_vpn.json`.
- **Ошибка Go при сборке:** установщик скачивает Go сам; если загрузка не удалась, поставьте Go вручную с [официальной страницы](https://go.dev/dl/) и запустите `./install.sh --go /path/to/go`. Подробности — в `~/.local/share/AmneziaBrowserVPN/install.log`.
- **Порт занят:** host берёт первый свободный порт начиная с 1080 и пишет пару «PID PORT» в `~/.config/AmneziaBrowserVPN/proxy.pid`. Принудительно задать порт можно переменной `AMNEZIA_PROXY_PORT` в окружении браузера.
- **Сайт не открывается:** проверьте профиль командой `~/.local/share/AmneziaBrowserVPN/native/AmneziaBrowserVpnHost check profile.conf` — она печатает адреса, DNS, MTU и пропущенные параметры. Журнал компонента: `~/.config/AmneziaBrowserVPN/proxy.log`; подробный вывод включается переменной `AMNEZIA_LOG_LEVEL=verbose` в окружении браузера.
- **«Пропущены неподдерживаемые параметры»:** так и должно быть для конфигов wg-quick (`Table`, `PreUp`, теги `J1`–`J3`): userspace-туннелю они не нужны.
- **Endpoint задан доменным именем:** host разрешает имя в IP перед подключением; если имя не разрешается, соединение не начнётся — используйте IP или рабочий DNS.
- **Snap/Flatpak или нестандартный пакет браузера:** Native Messaging в sandbox недоступен; используйте пакет из репозитория дистрибутива.
- **Расширение не управляет прокси или WebRTC:** проверьте политики браузера и другие расширения, которые контролируют те же настройки.
- **Нет `nc` или `wl-copy`/`xclip`/`xsel`:** установка не прерывается. Без `nc` проверка сети идёт через `/dev/tcp`; без утилиты буфера обмена путь к `extension` просто печатается в терминале. При необходимости поставьте нужную утилиту из репозитория дистрибутива.
- **Нет `curl` или `wget`:** установщик не сможет скачать Go и модули. Поставьте `curl` или `wget` либо используйте `--go` и `--offline` с заранее подготовленными Go и модулями.

</details>

## Структура проекта

| Путь | Назначение |
|---|---|
| `extension/` | Manifest V3, интерфейс, локальные профили и управление прокси Chromium. |
| `native/main.go` | Native Messaging host: подкоманды `--version`, `check`, `proxy`, `install`, `uninstall`, разбор конфига и SOCKS5 TCP CONNECT-мост. |
| `native/registration.go` | Регистрация и удаление Native Messaging для браузеров на Chromium текущего пользователя. |
| `native/process_linux.go` | Запуск и обнаружение процесса туннеля на Linux через `/proc`. |
| `native/process_other.go` | Заглушки, чтобы `go vet` и `go test` работали вне Linux. |
| `native/build.sh` | Сборка исполняемого файла для текущей архитектуры. |
| `native/install.sh` | Обёртка над `host install` / `host uninstall`. |
| `native/common.sh` | Общие функции установщика: разбор `proxy.pid`, остановка туннеля, поиск браузера, буфер обмена. |
| `install.sh` | Установка в один запуск; `uninstall.sh` — удаление. |
| `native/main_test.go`, `native/proxy_state_test.go` | Тесты разбора конфигов, endpoint и состояния прокси. |
| `native/THIRD_PARTY.md` | Сведения об основной внешней зависимости. |
| `docs/assets/banner.png` | Баннер репозитория; генератор в репозиторий не входит. |
| `.github/` | Шаблоны issue и pull request, контактные ссылки. |

Chrome документирует каталоги Native Messaging для Linux: `~/.config/google-chrome/NativeMessagingHosts`, `~/.config/google-chrome-for-testing/NativeMessagingHosts` и `~/.config/chromium/NativeMessagingHosts`. См. [Chrome for Developers: Native messaging](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging#native-messaging-host-location) и [Microsoft Edge: Native messaging](https://learn.microsoft.com/en-us/microsoft-edge/extensions/developer-guide/native-messaging).

## Другие платформы

| Платформа | Репозиторий |
|---|---|
| Windows 10/11 | [AmneziaBrowserExtensionWindows](https://github.com/DanOrLove/AmneziaBrowserExtensionWindows) |
| macOS 11+ | [AmneziaBrowserExtensionMacOS](https://github.com/DanOrLove/AmneziaBrowserExtensionMacOS) |
| Linux x86_64 / arm64 | [AmneziaBrowserExtensionLinux](https://github.com/DanOrLove/AmneziaBrowserExtensionLinux) — этот репозиторий |

## FAQ

<details>
<summary><b>Короткие ответы</b></summary>

**Нужны ли root или sudo?**

Нет. Host и расширение устанавливаются в домашний каталог пользователя, Native Messaging регистрируется в `$XDG_CONFIG_HOME`. Установщик не вызывает `sudo`.

**Это VPN для всей системы?**

Нет. Через туннель идёт только трафик браузеров на Chromium, которым управляет расширение. Системные маршруты и другие приложения не меняются.

**Туннелируется ли UDP или QUIC?**

Нет. SOCKS5-мост поддерживает только TCP CONNECT. WebRTC UDP блокируется при подключении, остальной UDP не поддерживается.

**Где хранятся конфиги и ключи?**

Профили — в `chrome.storage.local` браузера. На время подключения host пишет `active.conf` в `~/.config/AmneziaBrowserVPN` с правами `0600`. Приватный ключ хранится в открытом виде для вашего пользователя Linux, поэтому не публикуйте конфиги.

**Почему расширение не ставится из Chrome Web Store?**

Chrome не устанавливает сторонние CRX без политики или публикации в магазине. Поэтому расширение подключается вручную через «Загрузить распакованное» — это единственный ручной шаг установки.

</details>

## Разработка

Нужен Go 1.25+. Установщик умеет скачивать его сам; для локальной разработки достаточно системного Go.

```sh
# сборка host для текущей архитектуры (GOOS=linux, CGO_ENABLED=0)
bash ./native/build.sh

# проверки и тесты
cd native
go vet ./...
go test ./...
```

`native/build.sh` собирает `native/AmneziaBrowserVpnHost` с `-trimpath -buildvcs=false -ldflags "-s -w"` и проверяет `--version`. Тесты покрывают разбор конфигов AmneziaWG, Endpoint, состояние прокси и локальные профили; заглушки в `process_other.go` позволяют запускать `go vet` и `go test` вне Linux.

CLI host:

```sh
native/AmneziaBrowserVpnHost --version
native/AmneziaBrowserVpnHost check profile.conf
native/AmneziaBrowserVpnHost proxy profile.conf [port]
native/AmneziaBrowserVpnHost install
native/AmneziaBrowserVpnHost uninstall
```

`check` печатает адреса, DNS, MTU и пропущенные параметры, не запуская туннель. `proxy` запускает SOCKS5 и userspace-туннель вручную; порт по умолчанию — 1080. Подробный журнал включается `AMNEZIA_LOG_LEVEL=verbose`.

## English

<details>
<summary><b>Full English description</b></summary>

**Amnezia Browser VPN for Linux** is a Chromium extension plus a local Native Messaging host. The extension routes browser traffic through a loopback SOCKS5 proxy; the host runs AmneziaWG in a userspace network stack. Linux system routes and other applications stay untouched.

Three properties define the project: only Chromium browsers are routed; installation needs no root; Linux routes and other applications stay unchanged.

> **Status:** early prototype. Build, config parsing, and Native Messaging registration are covered by automated checks, but the tunnel still needs confirmation on real Linux distributions and browser packages. TCP web traffic is supported; UDP traffic is not tunneled. Review [Limitations and security](#limitations-and-security) before relying on it.

### Features

- Import an AmneziaWG/WireGuard profile from a `.conf` file or pasted text. Store multiple profiles locally, select one, or delete it.
- Connect and disconnect from the extension popup. Disconnecting restores the previous browser proxy and WebRTC settings.
- Route Chromium web traffic through a local SOCKS5 proxy backed by an AmneziaWG userspace tunnel.
- The proxy picks the first free port (1080, then 1081 and so on) and reports it to the extension, so a busy port does not block the connection. Override it with `AMNEZIA_PROXY_PORT`.
- Leave Linux system routes and other applications unchanged.
- Disable WebRTC UDP while connected because it cannot use the SOCKS5 proxy.
- Install with one command. The installer checks the system, downloads Go, builds the host, registers Native Messaging, and prints the extension ID. No administrator rights are required.

### How this differs from a regular VPN

| | Amnezia Browser VPN | System VPN (typical) |
|---|---|---|
| Whole-system traffic | **unchanged** | redirected entirely |
| Administrator rights | **not required** | usually required for TUN and routes |
| Other applications | connect directly | go through the VPN |
| UDP | **not tunneled**, WebRTC UDP is blocked | usually tunneled |
| Installation | one script for the current user, everything in XDG | system installer or service |
| Scope | Chromium browsers only | the whole system |

This compares the operating model, not encryption quality: the tunnel uses AmneziaWG. If you need a VPN for the whole system, this project does not replace a system client.

### Requirements

- Linux on x86_64/amd64 or aarch64/arm64.
- Chromium, Google Chrome, Microsoft Edge, Brave, or Vivaldi from a standard system package.
- Internet access on first install: the installer downloads Go and the Go modules itself (about 150 MB). Go 1.25+ is required and does not need to be installed beforehand.
- An AmneziaWG profile in WireGuard INI format (`[Interface]`, `[Peer]`).
- `bash`, `tar`, `uname`, `awk`, and `curl` or `wget`. `nc` and `wl-copy`/`xclip`/`xsel` are optional.

The installer works for the current user without administrator rights: the host and the extension live in `$XDG_DATA_HOME/AmneziaBrowserVPN` (default `~/.local/share/AmneziaBrowserVPN`), and Native Messaging is registered in `$XDG_CONFIG_HOME` (default `~/.config`). Sandboxed Snap/Flatpak browser packages do not support Native Messaging.

### Installation

From the root of the extracted archive:

```sh
chmod +x ./install.sh && ./install.sh
```

A single run checks Linux and the architecture, downloads Go 1.25+ (about 150 MB with modules), builds the host, registers Native Messaging, and opens the extensions page. No administrator rights are required. Everything is logged to `~/.local/share/AmneziaBrowserVPN/install.log`.

Options:

| Flag | Action |
|---|---|
| `--auto-load` | launch the browser with the extension (`--load-extension`); does nothing if the browser is already running |
| `--skip-browser` | do not open a browser |
| `--go /path/to/go` | use the given Go 1.25+ instead of searching or downloading |
| `--goproxy https://goproxy.io,direct` | set a custom `GOPROXY` |
| `--fresh-go` | download Go again even if a suitable version exists |
| `--offline` | no network access; Go and modules must be present |
| `--skip-build` | do not build, reuse an existing `native/AmneziaBrowserVpnHost` (debug/tests) |
| `--uninstall` | same as `./uninstall.sh` |
| `-h`, `--help` | help |

The individual steps remain available:

```sh
bash ./native/build.sh
bash ./native/install.sh          # host install
bash ./native/install.sh --uninstall
```

What a single installer run does: it checks Linux and the architecture (x86_64/amd64, aarch64/arm64); checks internet access (`nc -z go.dev 443`, falling back to `/dev/tcp` when `nc` is missing); finds Go 1.25+ (`--go` → `~/.local/share/AmneziaBrowserVPN/tools/go/bin/go` → `PATH`) or downloads the official build from go.dev and verifies its SHA-256; downloads the Go modules (falling back to mirrors when `proxy.golang.org` is unreachable); builds `native/AmneziaBrowserVpnHost` and verifies `--version`; stops a running tunnel so the files can be replaced; copies the host and the extension into `~/.local/share/AmneziaBrowserVPN`; registers Native Messaging for the Chromium-based browsers it finds (Chrome, Chrome for Testing, Chrome Beta/Dev/Unstable, Chromium, Edge, Brave, Vivaldi); prints the extension ID, copies the `extension` folder path to the clipboard (`wl-copy`/`xclip`/`xsel`), and opens the extensions page.

Load the extension in the browser. Chrome does not install third-party CRX files without a policy or a Chrome Web Store listing, so this is the only manual step:

1. Open `chrome://extensions` (or `edge://extensions`, `brave://extensions`, `vivaldi://extensions`).
2. Enable **Developer mode**.
3. Click **Load unpacked** and choose `~/.local/share/AmneziaBrowserVPN/extension` (the path is already in the clipboard — press `Ctrl+V`).
4. Approve the extension permissions for proxy, privacy settings, and Native Messaging.

Restart the browser if it was open during installation. You can delete the extracted source folder afterwards: the host and the extension run from `~/.local/share/AmneziaBrowserVPN`.

### First connection and usage

1. Click the **Amnezia Browser VPN** toolbar icon.
2. Under **Add config**, choose a `.conf` file or paste the profile text. Enter a name and click **Save config**.
3. Select the profile and click **Connect**.
4. Open a website. AmneziaWG performs its handshake on the first network request; starting the local proxy alone does not prove that the VPN server is reachable.
5. Check the public IP in the browser before and after connecting. Other Linux applications should continue using the normal system connection.
6. Click **Disconnect VPN** to stop the tunnel and restore the previous browser proxy and WebRTC settings.

### Rebuild and update

Run `./install.sh` again: it rebuilds the host, refreshes the installed files, and rewrites the Native Messaging registration. Then reload the extension on the extensions page or restart the browser. Profiles remain in local extension storage when the extension is updated; removing the extension may delete them, so keep the original `.conf` files separately.

### Uninstall

```sh
./uninstall.sh              # asks for confirmation
./uninstall.sh --force      # no confirmation
./uninstall.sh --keep-data  # keep the log and working data
```

The uninstaller stops the tunnel, removes the Native Messaging registration, deletes the built `native/AmneziaBrowserVpnHost`, `~/.local/share/AmneziaBrowserVPN` (log and downloaded Go), and `~/.config/AmneziaBrowserVPN`. An extension loaded through **Load unpacked** must be removed on the browser extensions page.

### How it works

The extension first verifies that it controls the proxy and WebRTC settings. The host parses the config, resolves a hostname endpoint to an IP, picks a free port, and starts a detached `proxy` process, writing `PID PORT` to `~/.config/AmneziaBrowserVPN/proxy.pid`. `amneziawg-go` creates a userspace `netstack` with the addresses, DNS, and MTU from the profile; no TUN device and no root are needed. SOCKS5 accepts TCP CONNECT only: the browser sends HTTP/HTTPS to `127.0.0.1`, the host dials through the tunnel, and packets reach the VPN server over UDP. Other applications keep the system route. On disconnect, the tunnel stops first, then the previous proxy and WebRTC settings are restored.

### Limitations and security

> [!WARNING]
> This is an early prototype. Build, config parsing, and Native Messaging registration are covered by automated checks, but the tunnel still needs confirmation on real Linux distributions and browser packages.

> [!NOTE]
> The SOCKS5 bridge carries TCP CONNECT only. UDP applications and QUIC are not tunneled. The extension blocks WebRTC UDP that cannot use the proxy, but other UDP traffic is unsupported.

> [!IMPORTANT]
> Profiles in `chrome.storage.local` and the temporary `active.conf` contain the private key in plaintext accessible to your Linux account. Do not publish your profiles. Remove the app data folder when you no longer use the application.

- A successful start only confirms that the local proxy is listening. Verify connectivity with a browser request and a public-IP check.
- The config `DNS` setting must contain DNS server IP addresses; when the field is missing, `1.1.1.1` is used inside the tunnel.
- The unauthenticated SOCKS5 proxy listens on loopback only (`127.0.0.1`). The extension configures the Chromium proxy; Linux system proxy settings and other applications are not redirected.
- Use a profile you are authorized to use, and confirm that the connection works on your Linux system before relying on it.
- A working VPN server and a valid profile are required. The project does not provide servers, subscriptions, or accounts.

### Troubleshooting

- **“Native host has exited” / host not found:** rerun `./install.sh` and restart the browser. Check the registration file: `cat ~/.config/google-chrome/NativeMessagingHosts/com.amnezia.browser_vpn.json`.
- **Go build error:** the installer downloads Go automatically; if that fails, install Go from the [official downloads page](https://go.dev/dl/) and run `./install.sh --go /path/to/go`. Details are in `~/.local/share/AmneziaBrowserVPN/install.log`.
- **Port is busy:** the host takes the first free port starting at 1080 and writes a “PID PORT” pair to `~/.config/AmneziaBrowserVPN/proxy.pid`. Force a port with the `AMNEZIA_PROXY_PORT` environment variable of the browser.
- **A website does not load:** validate the profile with `~/.local/share/AmneziaBrowserVPN/native/AmneziaBrowserVpnHost check profile.conf` — it prints addresses, DNS, MTU, and skipped parameters. The component log is `~/.config/AmneziaBrowserVPN/proxy.log`; set `AMNEZIA_LOG_LEVEL=verbose` in the browser environment for detailed output.
- **“Skipped unsupported parameters”:** expected for wg-quick configs (`Table`, `PreUp`, `J1`–`J3` tags): a userspace tunnel does not need them.
- **Endpoint is a hostname:** the host resolves it to an IP before connecting; if the name does not resolve, the connection cannot start — use an IP or a working DNS.
- **Snap/Flatpak or a nonstandard browser package:** Native Messaging is unavailable inside the sandbox; use the distribution package.
- **The extension cannot change proxy or WebRTC settings:** check browser policies and other extensions that may control the same settings.
- **No `nc` or `wl-copy`/`xclip`/`xsel`:** installation continues. Without `nc`, the network check uses `/dev/tcp`; without a clipboard tool, the `extension` path is printed in the terminal. Install the utility from your distribution if needed.
- **No `curl` or `wget`:** the installer cannot download Go and modules. Install one of them, or use `--go` and `--offline` with Go and modules prepared in advance.

### Project layout

- `extension/` — Manifest V3 UI, local profile storage, and Chromium proxy control.
- `native/main.go` — Native Messaging host with the `--version`, `check`, `proxy`, `install`, and `uninstall` subcommands, config parsing, and the SOCKS5 TCP CONNECT bridge.
- `native/registration.go` — registers/unregisters Native Messaging for Chromium-based browsers of the current user.
- `native/process_linux.go` — launches and checks the tunnel process on Linux via `/proc`.
- `native/process_other.go` — stubs that keep `go vet`/`go test` working outside Linux.
- `native/build.sh` — builds the executable for the current architecture.
- `native/install.sh` — thin wrapper around `host install` / `host uninstall`.
- `native/common.sh` — shared installer helpers: `proxy.pid` parsing, tunnel shutdown, browser discovery, clipboard.
- `install.sh` — one-shot installer; `uninstall.sh` — removal.
- `native/main_test.go`, `native/proxy_state_test.go` — config parsing, endpoint, and proxy state tests.
- `native/THIRD_PARTY.md` — information about the main third-party dependency.

The documented Chrome Native Messaging directories on Linux are `~/.config/google-chrome/NativeMessagingHosts`, `~/.config/google-chrome-for-testing/NativeMessagingHosts`, and `~/.config/chromium/NativeMessagingHosts`. See [Chrome for Developers: Native messaging](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging#native-messaging-host-location) and [Microsoft Edge: Native messaging](https://learn.microsoft.com/en-us/microsoft-edge/extensions/developer-guide/native-messaging).

### Other platforms

| Platform | Repository |
|---|---|
| Windows 10/11 | [AmneziaBrowserExtensionWindows](https://github.com/DanOrLove/AmneziaBrowserExtensionWindows) |
| macOS 11+ | [AmneziaBrowserExtensionMacOS](https://github.com/DanOrLove/AmneziaBrowserExtensionMacOS) |
| Linux x86_64 / arm64 | [AmneziaBrowserExtensionLinux](https://github.com/DanOrLove/AmneziaBrowserExtensionLinux) — this repository |

### FAQ

**Are root or sudo required?**

No. The host and the extension are installed in the user home directory, and Native Messaging is registered in `$XDG_CONFIG_HOME`. The installer does not call `sudo`.

**Is this a VPN for the whole system?**

No. Only traffic from Chromium browsers controlled by the extension goes through the tunnel. System routes and other applications are unchanged.

**Is UDP or QUIC tunneled?**

No. The SOCKS5 bridge supports TCP CONNECT only. WebRTC UDP is blocked while connected; other UDP traffic is unsupported.

**Where are profiles and keys stored?**

Profiles live in the browser `chrome.storage.local`. While connected, the host writes `active.conf` to `~/.config/AmneziaBrowserVPN` with `0600` permissions. The private key is stored in plaintext for your Linux account, so do not publish profiles.

**Why is the extension not on the Chrome Web Store?**

Chrome does not install third-party CRX files without a policy or a store listing, so the extension is loaded manually through **Load unpacked**. That is the only manual installation step.

### Development

Go 1.25+ is required. The installer can download it; for local development the system Go is enough.

```sh
bash ./native/build.sh

cd native
go vet ./...
go test ./...
```

The host CLI supports `--version`, `check <file>`, `proxy <config> [port]`, `install`, and `uninstall`. `check` prints addresses, DNS, MTU, and skipped parameters without starting the tunnel. `AMNEZIA_LOG_LEVEL=verbose` enables detailed logs.

</details>

<p align="center"><sub>Проект развивается как ранний прототип. Факты, команды и ограничения — в разделах выше.</sub></p>
