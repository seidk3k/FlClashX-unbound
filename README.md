# FlClashX-unbound

[![Build Unbound](https://github.com/seidk3k/FlClashX-unbound/actions/workflows/build-unbound.yml/badge.svg?branch=main)](https://github.com/seidk3k/FlClashX-unbound/actions/workflows/build-unbound.yml) · [Releases](https://github.com/seidk3k/FlClashX-unbound/releases) · [Issues](https://github.com/seidk3k/FlClashX-unbound/issues) · [English](#english) · [Русский](#русский) · [Changelog](CHANGELOG.md) · [Upstream README](README.upstream.md)

Fork of [flclashx/FlClashX](https://github.com/flclashx/FlClashX) (based on [FlClash](https://github.com/chen08209/FlClash) and [Mihomo](https://github.com/MetaCubeX/mihomo)) maintained at [seidk3k/FlClashX-unbound](https://github.com/seidk3k/FlClashX-unbound).

---

## English

### Purpose

FlClashX-unbound adds full configurable subscription request header overrides and a one-click dump of the current device's default headers. It is designed for managing client/device headers cleanly on Windows and Android and transferring exact header profiles between devices without hardcoding personal values.

### Key differences from upstream FlClashX

- **Base**: [`flclashx/FlClashX` v0.5.13](https://github.com/flclashx/FlClashX/releases/tag/v0.5.13) (Mihomo `v1.19.36`).
- **Subscription header overrides** (`Settings → Subscription headers / HWID`):
  - Global toggle (`headerOverrideEnabled`, default `false`).
  - Individual override fields for `User-Agent`, `x-hwid`, `x-device-os`, `x-ver-os`, and `x-device-model`.
  - Multiline extra headers field (`Key: Value` per line; empty lines, `#` comments, and invalid lines are ignored).
  - Case-insensitive deduplicated header merging across `Request._download`, `DownloadAdapter.fetch`, and Mihomo `proxy-providers` / `rule-providers` (plus `global-ua`).
  - Any empty override field falls back to the device's native default value.
- **Unchanged default behavior**: When header override is disabled, behavior is identical to upstream FlClashX.
- **Device default header dump**:
  - Displays the native unspoofed headers generated on the current device.
  - **Copy header dump** copies clean `Key: Value` lines to the clipboard.
  - **Fill fields with defaults** populates the five standard override fields with the device's native values.
  - **Import batch** parses a pasted `Header: Value` block into the five standard fields and routes all other headers into extra headers.
  - **Reset all** clears all override fields and disables overrides.
- **VLESS export** (`Profiles → ⋮ → Export VLESS`):
  - Exports all valid `vless://` nodes from the selected profile's `proxies:`, resolved local `proxy-providers` cache YAML files, and raw `vless://` entries (deduplicated).
  - Enforces Reality priority (`reality-opts` with non-empty `public-key` before `tls: true`), supports `tcp` (`http-opts`), `ws`, `grpc`, `h2`, `httpupgrade`, and `xhttp`/`splithttp`, preserves `encryption`, `flow`, `packetEncoding`, IPv6 brackets, and encodes spaces as `%20`.
  - Output format: `<Name>\n\nvless://...\n\n...` (UTF-8 without BOM), saved as `<ProviderName>.txt` to Downloads (Windows/Desktop direct overwrite; Android Scoped Storage via `MediaStore.Downloads` without `MANAGE_EXTERNAL_STORAGE`).
- **Localization**: Added English and Russian UI strings (`arb/intl_en.arb`, `arb/intl_ru.arb`).
- **Auto-updates**: Update repository constant redirected from `flclashx/FlClashX` to `seidk3k/FlClashX-unbound` (`lib/common/constant.dart`), preventing upstream updates from overwriting this fork.
- **CI workflow**: `.github/workflows/build-unbound.yml` runs code generation and focused tests on every trigger. Pushes to `main` build Windows amd64 ZIP and Android `arm64-v8a` APK; release tags and manual runs can build the broader platform matrix.

### Usage

1. Open **Settings → Subscription headers / HWID**.
2. Inspect or click **Copy header dump** to export the current device's default headers:
   ```text
   User-Agent: <your-user-agent>
   x-hwid: <your-hwid>
   x-device-os: <your-os>
   x-ver-os: <your-os-version>
   x-device-model: <your-device-model>
   ```
3. To override headers:
   - Enable **Enable header overrides**.
   - Click **Fill fields with defaults** (to edit only 1–2 fields), type directly into individual fields, or click **Import batch** and paste a `Header: Value` block:
     ```text
     User-Agent: <custom-user-agent>
     x-hwid: <custom-hwid>
     x-device-os: <custom-os>
     x-ver-os: <custom-os-version>
     x-device-model: <custom-device-model>
     x-app-version: <custom-version>
     x-client: <custom-client>
     ```
   - Use **Reset all** to disable overrides and clear all fields.

### Build

#### GitHub Actions

`.github/workflows/build-unbound.yml` runs on `workflow_dispatch`, pushes to `main`, and `v*-u[0-9]*` tags validated against `^v[0-9]+(\.[0-9]+){2,3}-u[0-9]+$`. Release tags use `v<base>-u<N>`: `-u1` is titled `<base> — unbound`, later revisions use `<base> — unbound (rN)`. Tagged releases require all four persistent Android signing secrets.

| Trigger | Builds |
| --- | --- |
| Push to `main` | Android `arm64-v8a` APK and Windows amd64 portable ZIP |
| Manual: `all` | Android split ABI + universal APKs; Linux amd64/arm64 (`.deb`, `.AppImage`, `.rpm`); macOS amd64/arm64 (`.dmg`); Windows amd64/arm64 (setup `.exe` + ZIP) |
| Manual: `android` / `desktop` | Selected platform group |
| Valid release tag | Full matrix above, then release assets + `SHA256SUMS.txt`; publication requires persistent Android signing secrets |

macOS packages are unsigned. ARM64 Linux/Windows use upstream-compatible Flutter master; those runner/toolchain jobs may depend on hosted runner availability. Main-branch Android artifacts use a temporary signing key and are not release-signature compatible.

#### Local build

Requirements: Flutter `3.50.2`, Go `1.27.1`, Rust `1.99.0` (targets `x86_64-pc-windows-msvc` and `aarch64-linux-android`), JDK 17, Android SDK/NDK (`platforms;android-37.0`, `build-tools;37.0.0`, `ndk;28.2.13676358`), and on Windows: Visual Studio 2022 Build Tools (C++, CMake, Windows SDK, VC ATL) + LLVM (`LIBCLANG_PATH` for Android cross-builds).

```bash
flutter pub get
dart run intl_utils:generate
dart run build_runner build --delete-conflicting-outputs
flutter test test/subscription_headers_test.dart

# Android arm64-v8a APK -> dist/
dart setup.dart android --arch arm64 --env stable -v

# Windows amd64 portable ZIP -> dist/
dart setup.dart windows --arch amd64 --targets zip --env stable -v
```

### Android APK signing note

APKs built by this fork are signed with a different certificate than upstream `flclashx/FlClashX`. Android will refuse an in-place upgrade over the upstream app; uninstall upstream first (back up your profiles if needed). CI artifacts from branch/manual runs use a temporary key and are not upgrade-compatible with later builds. Tagged releases use the persistent keystore configured by repository secrets.

### Credits & License

Original upstream projects: [flclashx/FlClashX](https://github.com/flclashx/FlClashX) and [chen08209/FlClash](https://github.com/chen08209/FlClash). See [README.upstream.md](README.upstream.md) for upstream documentation and [LICENSE](LICENSE) for license terms.

---

## Русский

### Назначение

FlClashX-unbound добавляет настраиваемую подмену HTTP-заголовков подписки и дамп дефолтных заголовков текущего устройства в один клик. Форк предназначен для удобного управления заголовками на Windows и Android и переноса параметров между устройствами без хардкода личных данных.

### Ключевые отличия от оригинала FlClashX

- **База**: [`flclashx/FlClashX` v0.5.13](https://github.com/flclashx/FlClashX/releases/tag/v0.5.13) (Mihomo `v1.19.36`).
- **Подмена заголовков подписки** (`Настройки → Подмена заголовков / HWID`):
  - Общий переключатель (`headerOverrideEnabled`, по умолчанию `false`).
  - Отдельные поля для `User-Agent`, `x-hwid`, `x-device-os`, `x-ver-os` и `x-device-model`.
  - Многострочное поле дополнительных заголовков (`Key: Value` по одной строке; пустые строки, комментарии `#` и некорректные строки игнорируются).
  - Регистронезависимое слияние без дубликатов во всех точках загрузки (`Request._download`, `DownloadAdapter.fetch`) и при передаче заголовков в Mihomo `proxy-providers` / `rule-providers` (включая `global-ua`).
  - Пустые стандартные поля автоматически подставляют родное значение текущего устройства.
- **Поведение по умолчанию**: при выключенном переключателе работа полностью совпадает с оригинальным FlClashX.
- **Дамп дефолтных заголовков устройства**:
  - Карточка с реальными неподменёнными заголовками этого устройства.
  - **Скопировать дамп** — копирует чистые строки `Key: Value` в буфер обмена.
  - **Заполнить поля дефолтами** — подставляет родные значения в 5 стандартных полей.
  - **Импорт пачкой** — разбирает вставленный текст формата `Header: Value`: 5 стандартных заголовков раскладываются по своим полям, остальные попадают в дополнительные.
  - **Сбросить всё** — очищает все поля и выключает подмену.
- **Экспорт VLESS** (`Профили → ⋮ → Экспорт VLESS`):
  - Экспортирует все валидные `vless://` узлы из `proxies:` выбранного профиля, локальных закэшированных `proxy-providers` и сырых `vless://` строк (без дубликатов).
  - Проверяет `reality-opts` (с непустым `public-key`) раньше `tls: true`, поддерживает `tcp` (`http-opts`), `ws`, `grpc`, `h2`, `httpupgrade` и `xhttp`/`splithttp`, сохраняет `encryption`, `flow`, `packetEncoding`, скобки для IPv6 и кодирует пробелы как `%20`.
  - Формат: `<Name>\n\nvless://...\n\n...` (UTF-8 без BOM), сохранение в `<ProviderName>.txt` в «Загрузки» (Windows/Desktop — прямая перезапись; Android — Scoped Storage через `MediaStore.Downloads` без `MANAGE_EXTERNAL_STORAGE`).
- **Локализация**: добавлены строки интерфейса на русском и английском (`arb/intl_ru.arb`, `arb/intl_en.arb`).
- **Автообновления**: проверка обновлений перенаправлена с `flclashx/FlClashX` на `seidk3k/FlClashX-unbound` (`lib/common/constant.dart`), чтобы апдейтер оригинала не перезаписал модифицированную сборку.
- **CI workflow**: `.github/workflows/build-unbound.yml` запускает генерацию кода и целевые тесты. Push в `main` собирает Windows amd64 ZIP и Android `arm64-v8a` APK; релизные теги и ручной запуск поддерживают расширенную матрицу платформ.

### Использование

1. Откройте **Настройки → Подмена заголовков / HWID**.
2. Просмотрите или нажмите **Скопировать дамп**, чтобы выгрузить родные заголовки устройства:
   ```text
   User-Agent: <your-user-agent>
   x-hwid: <your-hwid>
   x-device-os: <your-os>
   x-ver-os: <your-os-version>
   x-device-model: <your-device-model>
   ```
3. Для подмены:
   - Включите **Включить подмену заголовков**.
   - Нажмите **Заполнить поля дефолтами** (если нужно изменить только 1–2 поля), заполните поля вручную или нажмите **Импорт пачкой** и вставьте блок `Header: Value`:
     ```text
     User-Agent: <custom-user-agent>
     x-hwid: <custom-hwid>
     x-device-os: <custom-os>
     x-ver-os: <custom-os-version>
     x-device-model: <custom-device-model>
     x-app-version: <custom-version>
     x-client: <custom-client>
     ```
   - Кнопка **Сбросить всё** очищает поля и отключает подмену.

### Сборка

#### GitHub Actions

`.github/workflows/build-unbound.yml` запускается вручную (`workflow_dispatch`), по `push` в `main` и по тегам `v*-u[0-9]*`, которые проверяются по шаблону `^v[0-9]+(\.[0-9]+){2,3}-u[0-9]+$`. Формат тегов — `v<base>-u<N>`: `-u1` получает заголовок `<base> — unbound`, следующие ревизии — `<base> — unbound (rN)`. Для релизных тегов обязательны все четыре постоянных секрета Android-подписи.

| Запуск | Сборки |
| --- | --- |
| Push в `main` | Android `arm64-v8a` APK и Windows amd64 portable ZIP |
| Вручную: `all` | Android split ABI + universal APK; Linux amd64/arm64 (`.deb`, `.AppImage`, `.rpm`); macOS amd64/arm64 (`.dmg`); Windows amd64/arm64 (setup `.exe` + ZIP) |
| Вручную: `android` / `desktop` | Выбранная группа платформ |
| Валидный релизный тег | Полная матрица выше, затем артефакты релиза и `SHA256SUMS.txt`; публикация требует постоянные секреты Android-подписи |

Пакеты macOS не подписываются. Для Linux/Windows ARM64 используются совместимые с upstream сборки Flutter master; доступность этих runner/toolchain задач зависит от hosted runners. Android-артефакты `main` подписываются временным ключом и не совместимы по подписи с релизами.

#### Локальная сборка

Требуются: Flutter `3.50.2`, Go `1.27.1`, Rust `1.99.0` (таргеты `x86_64-pc-windows-msvc` и `aarch64-linux-android`), JDK 17, Android SDK/NDK (`platforms;android-37.0`, `build-tools;37.0.0`, `ndk;28.2.13676358`), на Windows — Visual Studio 2022 Build Tools (C++, CMake, Windows SDK, VC ATL) и LLVM (`LIBCLANG_PATH` для кросс-сборки Android).

```bash
flutter pub get
dart run intl_utils:generate
dart run build_runner build --delete-conflicting-outputs
flutter test test/subscription_headers_test.dart

# Android arm64-v8a APK -> dist/
dart setup.dart android --arch arm64 --env stable -v

# Windows amd64 portable ZIP -> dist/
dart setup.dart windows --arch amd64 --targets zip --env stable -v
```

### Примечание о подписи Android APK

APK этого форка (локальные и CI-сборки) подписаны другим сертификатом относительно оригинального `flclashx/FlClashX`. Обновить оригинал поверх нельзя: перед установкой `FlClashX-unbound-android-arm64-v8a.apk` необходимо удалить оригинальное приложение (при необходимости предварительно сделав резервную копию профилей).

### Благодарности и лицензия

Оригинальные проекты: [flclashx/FlClashX](https://github.com/flclashx/FlClashX) и [chen08209/FlClash](https://github.com/chen08209/FlClash). Оригинальная документация сохранена в [README.upstream.md](README.upstream.md), условия лицензии — в [LICENSE](LICENSE).
