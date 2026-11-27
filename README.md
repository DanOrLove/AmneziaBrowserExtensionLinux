# Amnezia Browser VPN for Linux

Chromium extension and local Linux Native Messaging host for using an AmneziaWG/WireGuard profile in the browser. The host runs AmneziaWG in a userspace network stack and exposes a SOCKS5 proxy on loopback. Chromium web traffic uses that proxy; Linux system routes and other applications are not changed.

### Windows
Отдельный репозиторий для Windows-версии: https://github.com/DanOrLove/AmneziaBrowserExtensionWindows

### macOS
Отдельный репозиторий для macOS-версии: https://github.com/DanOrLove/AmneziaBrowserExtensionMacOS

> **Status:** early prototype. Build, config parsing, and Native Messaging registration are covered by automated checks, but the tunnel still needs confirmation on real Linux distributions and browser packages. TCP web traffic is supported; UDP traffic is not tunneled. Review [Limitations and security](#limitations-and-security) before relying on it.

## Русский

### Возможности

- Импорт конфигурации AmneziaWG/WireGuard из файла `.conf` или вставкой текста.
- Локальное хранение нескольких профилей, выбор и удаление профиля.
- Подключение и отключение из всплывающего окна расширения.
- Веб-трафик Chrome, Chromium, Edge, Brave и Vivaldi направляется через локальный SOCKS5 и userspace-туннель AmneziaWG.
- Прокси сам выбирает свободный порт (1080, затем 1081 и далее) и сообщает его расширению, поэтому занятый порт не мешает подключению.
- Системные маршруты Linux и трафик остальных приложений не меняются.
- При подключении расширение блокирует WebRTC UDP, который не может пройти через SOCKS5.

### Требования

- Linux на x86_64/amd64 или aarch64/arm64.
- Chromium, Google Chrome, Microsoft Edge, Brave или Vivaldi из стандартного системного пакета.
- Интернет при первой установке: установщик сам скачивает Go и Go-модули (около 150 МБ). Заранее ставить Go не нужно.
- Конфиг AmneziaWG в формате WireGuard INI (`[Interface]`, `[Peer]`).

Установка выполняется для текущего пользователя без прав администратора: компонент и расширение размещаются в `$XDG_DATA_HOME/AmneziaBrowserVPN` (по умолчанию `~/.local/share/AmneziaBrowserVPN`), а Native Messaging регистрируется в `$XDG_CONFIG_HOME` (по умолчанию `~/.config`). Изолированные Snap/Flatpak-пакеты браузеров Native Messaging не поддерживают.

### Установка

1. Скачайте ZIP этого репозитория и распакуйте его в папку.
2. Запустите установщик из корня проекта:

   ```sh
   chmod +x ./install.sh
   ./install.sh
   ```

   Один запуск делает всё:

   - проверяет Linux и архитектуру (x86_64/amd64, aarch64/arm64);
   - проверяет доступ в интернет (`nc -z go.dev 443`, при отсутствии `nc` — через `/dev/tcp`);
   - находит Go 1.25+ (`--go` → `~/.local/share/AmneziaBrowserVPN/tools/go/bin/go` → `PATH`) или скачивает официальную сборку с go.dev и сверяет её SHA-256;
   - скачивает Go-модули (если proxy.golang.org недоступен, пробует зеркала);
   - собирает `native/AmneziaBrowserVpnHost` для текущей архитектуры и проверяет `--version`;
   - останавливает ранее запущенный туннель, чтобы заменить файлы;
   - копирует host и расширение в `~/.local/share/AmneziaBrowserVPN`;
   - регистрирует Native Messaging для найденных браузеров на Chromium (Chrome, Chrome for Testing, Chrome Beta/Dev/Unstable, Chromium, Edge, Brave, Vivaldi);
   - печатает ID расширения, копирует путь к папке `extension` в буфер обмена (`wl-copy`/`xclip`/`xsel`) и открывает страницу расширений.

   Права администратора не нужны. Ход установки пишется в журнал `~/.local/share/AmneziaBrowserVPN/install.log`.

   Параметры:

   ```sh
   ./install.sh --auto-load         # открыть браузер сразу с расширением (--load-extension)
   ./install.sh --skip-browser      # не открывать браузер
   ./install.sh --go /usr/local/go/bin/go
   ./install.sh --goproxy https://goproxy.io,direct
   ./install.sh --fresh-go          # скачать Go заново
   ./install.sh --offline           # без обращения к интернету
   ./install.sh --skip-build        # не собирать, использовать существующий бинарь (отладка/тесты)
   ./install.sh --uninstall         # то же, что ./uninstall.sh
   ./install.sh -h                  # справка
   ```

   Отдельные шаги по-прежнему доступны:

   ```sh
   bash ./native/build.sh
   bash ./native/install.sh          # host install
   bash ./native/install.sh --uninstall
   ```

3. Подключите расширение в браузере. Chrome не устанавливает сторонние CRX без политики или публикации в Chrome Web Store, поэтому это единственный ручной шаг:

   1. Откройте `chrome://extensions` (или `edge://extensions`, `brave://extensions`, `vivaldi://extensions`).
   2. Включите **Режим разработчика**.
   3. Нажмите **Загрузить распакованное расширение** и выберите папку
      `~/.local/share/AmneziaBrowserVPN/extension` (путь уже в буфере обмена — `Ctrl+V`).
   4. Подтвердите разрешения расширения для прокси, настроек приватности и Native Messaging.
4. Перезапустите браузер, если он был открыт во время установки.

Папку с исходным кодом после установки можно удалить: host и расширение работают из `~/.local/share/AmneziaBrowserVPN`.

### Первое подключение и использование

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

Установщик удаления останавливает туннель, снимает регистрацию Native Messaging, удаляет собранный `native/AmneziaBrowserVpnHost`, папку `~/.local/share/AmneziaBrowserVPN` (с журналом и скачанным Go) и `~/.config/AmneziaBrowserVPN`. Расширение, подключённое через «Загрузить распакованное», нужно удалить на странице расширений браузера.

### Устранение неполадок

- **«Native host has exited» / компонент не найден:** повторите `./install.sh` и перезапустите браузер. Проверить регистрацию: `cat ~/.config/google-chrome/NativeMessagingHosts/com.amnezia.browser_vpn.json`.
- **Ошибка Go при сборке:** установщик скачивает Go сам; если загрузка не удалась, поставьте Go вручную с [официальной страницы](https://go.dev/dl/) и запустите `./install.sh --go /path/to/go`. Подробности — в `~/.local/share/AmneziaBrowserVPN/install.log`.
- **Порт занят:** host берёт первый свободный порт начиная с 1080 и пишет пару «PID PORT» в `~/.config/AmneziaBrowserVPN/proxy.pid`. Принудительно задать порт можно переменной `AMNEZIA_PROXY_PORT` в окружении браузера.
- **Сайт не открывается:** проверьте профиль командой
  `~/.local/share/AmneziaBrowserVPN/native/AmneziaBrowserVpnHost check profile.conf` — она печатает адреса, DNS, MTU и пропущенные параметры. Журнал компонента: `~/.config/AmneziaBrowserVPN/proxy.log`; подробный вывод включается переменной `AMNEZIA_LOG_LEVEL=verbose` в окружении браузера.
- **«Пропущены неподдерживаемые параметры»:** так и должно быть для конфигов wg-quick (`Table`, `PreUp`, теги `J1`–`J3`): userspace-туннелю они не нужны.
- **Endpoint задан доменным именем:** host разрешает имя в IP перед подключением; если имя не разрешается, соединение не начнётся — используйте IP или рабочий DNS.
- **Snap/Flatpak или нестандартный пакет браузера:** Native Messaging в sandbox недоступен; используйте пакет из репозитория дистрибутива.
- **Расширение не управляет прокси или WebRTC:** проверьте политики браузера и другие расширения, которые контролируют те же настройки.

### Ограничения и безопасность

- Это ранний прототип. SOCKS5-мост передаёт TCP CONNECT; UDP-приложения и QUIC не туннелируются. Расширение блокирует WebRTC UDP без прокси, но остальной UDP-трафик не поддерживается.
- Успешный запуск означает, что локальный прокси слушает порт. Проверяйте соединение запросом из браузера и сравнением внешнего IP.
- `DNS` в конфиге должен содержать IP-адреса DNS-серверов; если поле отсутствует, внутри туннеля используется `1.1.1.1`.
- Анонимный SOCKS5 слушает только loopback (`127.0.0.1`). Расширение настраивает прокси Chromium; системный прокси Linux и другие программы не перенаправляются.
- Профили в `chrome.storage.local` и временный `active.conf` содержат приватный ключ в открытом виде для вашего пользователя Linux. Не публикуйте конфиги и удаляйте рабочую папку данных, когда программа больше не нужна.
- Используйте профиль, которым вы вправе пользоваться, и проверяйте подключение на своей системе до повседневного использования.

### Структура проекта

- `extension/` — Manifest V3, интерфейс, локальные профили и управление прокси Chromium.
- `native/main.go` — Native Messaging host: подкоманды `--version`, `check`, `proxy`, `install`, `uninstall`, разбор конфига и SOCKS5 TCP CONNECT-мост.
- `native/registration.go` — регистрация/удаление Native Messaging для браузеров на Chromium текущего пользователя.
- `native/process_linux.go` — запуск и обнаружение процесса туннеля на Linux через `/proc`.
- `native/process_other.go` — заглушки, чтобы `go vet`/`go test` работали вне Linux.
- `native/build.sh` — сборка исполняемого файла для текущей архитектуры.
- `native/install.sh` — обёртка над `host install` / `host uninstall`.
- `native/common.sh` — общие функции установщика: разбор `proxy.pid`, остановка туннеля, поиск браузера, буфер обмена.
- `install.sh` — установка в один запуск; `uninstall.sh` — удаление.
- `native/main_test.go`, `native/proxy_state_test.go` — тесты разбора конфигов, endpoint и состояния прокси.
- `native/THIRD_PARTY.md` — сведения об основной внешней зависимости.

## English

### Features

- Import an AmneziaWG/WireGuard profile from a `.conf` file or pasted text.
- Store multiple profiles locally, select one, or delete it.
- Connect and disconnect from the extension popup.
- Route Chromium web traffic through a local SOCKS5 proxy backed by an AmneziaWG userspace tunnel.
- The proxy picks the first free port (1080, then 1081 and so on) and reports it to the extension, so a busy port does not block the connection.
- Leave Linux system routes and other applications unchanged.
- Disable WebRTC UDP while connected because it cannot use the SOCKS5 proxy.

### Requirements

- Linux on x86_64/amd64 or aarch64/arm64.
- Chromium, Google Chrome, Microsoft Edge, Brave, or Vivaldi from a standard system package.
- Internet access on first install: the installer downloads Go and the Go modules itself (about 150 MB). Go does not need to be installed beforehand.
- An AmneziaWG profile in WireGuard INI format (`[Interface]`, `[Peer]`).

The installer works for the current user without administrator rights: the host and the extension live in `$XDG_DATA_HOME/AmneziaBrowserVPN` (default `~/.local/share/AmneziaBrowserVPN`), and Native Messaging is registered in `$XDG_CONFIG_HOME` (default `~/.config`). Sandboxed Snap/Flatpak browser packages do not support Native Messaging.

### Installation

1. Download and extract this repository's ZIP archive.
2. Run the installer from the project root:

   ```sh
   chmod +x ./install.sh
   ./install.sh
   ```

   A single run does everything:

   - checks Linux and the architecture (x86_64/amd64, aarch64/arm64);
   - checks internet access (`nc -z go.dev 443`, falling back to `/dev/tcp` when `nc` is missing);
   - finds Go 1.25+ (`--go` → `~/.local/share/AmneziaBrowserVPN/tools/go/bin/go` → `PATH`) or downloads the official build from go.dev and verifies its SHA-256;
   - downloads the Go modules (falls back to mirrors when proxy.golang.org is unreachable);
   - builds `native/AmneziaBrowserVpnHost` for the current architecture and verifies `--version`;
   - stops a running tunnel so the files can be replaced;
   - copies the host and the extension into `~/.local/share/AmneziaBrowserVPN`;
   - registers Native Messaging for the Chromium-based browsers it finds (Chrome, Chrome for Testing, Chrome Beta/Dev/Unstable, Chromium, Edge, Brave, Vivaldi);
   - prints the extension ID, copies the `extension` folder path to the clipboard (`wl-copy`/`xclip`/`xsel`), and opens the extensions page.

   No administrator rights are required. Everything is logged to `~/.local/share/AmneziaBrowserVPN/install.log`.

   Options:

   ```sh
   ./install.sh --auto-load         # launch the browser with the extension (--load-extension)
   ./install.sh --skip-browser      # do not open a browser
   ./install.sh --go /usr/local/go/bin/go
   ./install.sh --goproxy https://goproxy.io,direct
   ./install.sh --fresh-go          # download Go again
   ./install.sh --offline           # no network access
   ./install.sh --skip-build        # do not build, reuse an existing binary (debug/tests)
   ./install.sh --uninstall         # same as ./uninstall.sh
   ./install.sh -h                  # help
   ```

   The individual steps remain available:

   ```sh
   bash ./native/build.sh
   bash ./native/install.sh          # host install
   bash ./native/install.sh --uninstall
   ```

3. Load the extension in the browser. Chrome does not install third-party CRX files without a policy or a Chrome Web Store listing, so this is the only manual step:

   1. Open `chrome://extensions` (or `edge://extensions`, `brave://extensions`, `vivaldi://extensions`).
   2. Enable **Developer mode**.
   3. Click **Load unpacked** and choose
      `~/.local/share/AmneziaBrowserVPN/extension` (the path is already in the clipboard — press `Ctrl+V`).
   4. Approve the extension permissions for proxy, privacy settings, and Native Messaging.
4. Restart the browser if it was open during installation.

You can delete the extracted source folder afterwards: the host and the extension run from `~/.local/share/AmneziaBrowserVPN`.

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

The uninstaller stops the tunnel, removes the Native Messaging registration, deletes the built `native/AmneziaBrowserVpnHost`, `~/.local/share/AmneziaBrowserVPN` (log and downloaded Go), and `~/.config/AmneziaBrowserVPN`. An extension loaded through **Load unpacked** must be removed on the browser's extensions page.

### Troubleshooting

- **“Native host has exited” / host not found:** rerun `./install.sh` and restart the browser. Check the registration file: `cat ~/.config/google-chrome/NativeMessagingHosts/com.amnezia.browser_vpn.json`.
- **Go build error:** the installer downloads Go automatically; if that fails, install Go from the [official downloads page](https://go.dev/dl/) and run `./install.sh --go /path/to/go`. Details are in `~/.local/share/AmneziaBrowserVPN/install.log`.
- **Port is busy:** the host takes the first free port starting at 1080 and writes a “PID PORT” pair to `~/.config/AmneziaBrowserVPN/proxy.pid`. Force a port with the `AMNEZIA_PROXY_PORT` environment variable of the browser.
- **A website does not load:** validate the profile with
  `~/.local/share/AmneziaBrowserVPN/native/AmneziaBrowserVpnHost check profile.conf` — it prints addresses, DNS, MTU, and skipped parameters. The component log is `~/.config/AmneziaBrowserVPN/proxy.log`; set `AMNEZIA_LOG_LEVEL=verbose` in the browser environment for detailed output.
- **“Skipped unsupported parameters”:** expected for wg-quick configs (`Table`, `PreUp`, `J1`–`J3` tags): a userspace tunnel does not need them.
- **Endpoint is a hostname:** the host resolves it to an IP before connecting; if the name does not resolve, the connection cannot start — use an IP or a working DNS.
- **Snap/Flatpak or a nonstandard browser package:** Native Messaging is unavailable inside the sandbox; use the distribution package.
- **The extension cannot change proxy or WebRTC settings:** check browser policies and other extensions that may control the same settings.

### Limitations and security

- This is an early prototype. The SOCKS5 bridge carries TCP CONNECT only; UDP applications and QUIC are not tunneled. The extension blocks WebRTC UDP that cannot use the proxy, but other UDP traffic is unsupported.
- A successful start only confirms that the local proxy is listening. Verify connectivity with a browser request and a public-IP check.
- The config's `DNS` setting must contain DNS server IP addresses; when the field is missing, `1.1.1.1` is used inside the tunnel.
- The unauthenticated SOCKS5 proxy listens on loopback only (`127.0.0.1`). The extension configures Chromium's proxy; Linux system proxy settings and other applications are not redirected.
- Profiles in `chrome.storage.local` and the temporary `active.conf` contain the private key in plaintext accessible to your Linux account. Do not publish your profiles. Remove the app data folder when you no longer use the application.
- Use a profile you are authorized to use, and confirm that the connection works on your Linux system before relying on it.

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

Chrome's documented Linux Native Messaging directories are `~/.config/google-chrome/NativeMessagingHosts`, `~/.config/google-chrome-for-testing/NativeMessagingHosts`, and `~/.config/chromium/NativeMessagingHosts`. See [Chrome for Developers: Native messaging](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging#native-messaging-host-location) and [Microsoft Edge: Native messaging](https://learn.microsoft.com/en-us/microsoft-edge/extensions/developer-guide/native-messaging) for browser-specific paths and manifest requirements.
