# Настройки

Базовые значения находятся в [settings.lua](../awesome/settings.lua). Создайте `settings.local.lua` рядом с `rc.lua` и верните из него Lua-таблицу. Именованные поля вложенных таблиц дополняют базовую конфигурацию. Массивы заменяются целиком. После сохранения нажмите Super+Ctrl+R. Изменения темы курсора применяются при следующем запуске скрипта `start`, который задаёт `XCURSOR_THEME` и `XCURSOR_SIZE` до запуска Awesome.

```lua
return {
    theme = "everforest",
    panel = { height = 36 },
    dock = { height = 68, icon_size = 38, spacing = 14 },
    desktop = { wallpaper = "~/Pictures/landscape.jpg" },
    animation = { enabled = false },
}
```

| Поле | Значение и единицы |
| --- | --- |
| `theme` | `tokyo-night`, `catppuccin-mocha`, `everforest`. Цвета интерфейса и встроенных обоев |
| `font`, `icon_theme`, `cursor_theme`, `cursor_size` | Строка формата Pango, имена установленных тем и размер курсора в пикселях |
| `terminal`, `terminal_exec` | Массивы аргументов быстрого запуска терминала и префикс запуска программы в терминале |
| `files`, `app_search`, `task_manager` | Команды открытия путей, полного списка приложений и диспетчера процессов |
| `network_settings`, `sound_settings` | Команды запуска системных окон настроек |
| `screenshot_command`, `screenshots` | Команда с интерфейсом ImageMagick `import` и каталог результата |
| `modkey`, `tags` | Имя основного X11-модификатора и массив имён рабочих столов. Цифровые сочетания назначаются для первых девяти |
| `keys` | Именованные сочетания. Первый элемент массива — X11 keysym, остальные — модификаторы. `"mod"` подставляет `modkey`, `false` отключает сочетание |
| `panel.height` | Высота верхней панели в пикселях |
| `panel.clock_format`, `panel.date_format`, `panel.date_locale` | Форматы `os.date` и локаль категории LC_TIME. `C` даёт английское сокращение месяца, например `03 Dec` |
| `dock.height`, `dock.icon_size`, `dock.spacing` | Независимые размеры в пикселях. Для иконок 34 px рекомендуем панель от 50 px |
| `dock.autohide`, `dock.hide_delay`, `dock.reveal_pixels`, `dock.edge_interval`, `dock.max_items` | Автоскрытие, задержка в секундах, зона раскрытия в пикселях, интервал проверки края и предел числа плиток |
| `dock.pinned` | Массив закреплений с полями `id`, `name`, `icon`, `command`, `classes` и необязательными `fallback` (резервное имя иконки) и `symbol` (встроенный SVG). Классы сравниваются с X11 WM_CLASS без учёта регистра |
| `desktop.show_icons`, `desktop.folder`, `desktop.wallpaper` | Исходная видимость и пути к папке и обоям. При отсутствии пути используются XDG Desktop и встроенные обои |
| `desktop.icon_size`, `desktop.cell_width`, `desktop.cell_height` | Размер значков и ячеек в пикселях |
| `windows.titlebar_height`, `windows.border_width`, `windows.gap` | Размеры заголовка, рамок и промежутков тайлинга в пикселях |
| `windows.snap_edge`, `windows.focus_follows_mouse` | Ширина зоны мышиной привязки, 0 отключает. Второй параметр включает фокус при наведении |
| `keyboard.layouts`, `keyboard.labels` | Согласованные массивы идентификаторов XKB и отображаемых меток |
| `keyboard.toggle`, `keyboard.osd_seconds` | Опция переключения XKB и время показа OSD в секундах |
| `animation.enabled`, `animation.seconds` | Включение анимации дока и её длительность в секундах |
| `stats.interval`, `stats.network_interface`, `stats.wifi_rows` | Частота получения счётчиков в секундах, интерфейс для подсчёта трафика и предел сетей в меню. По умолчанию используется интерфейс основного маршрута |
| `fixture`, `fixture_data` | Режим тестовых данных и переопределение показателей из таблицы ниже |

Можно задать другой файл локальных переопределений через `AWESOME_DESKTOP_SETTINGS=/путь/settings.lua`. Закрепления, тема и видимость рабочего стола могут запоминаться интерфейсом. Чтобы вновь применить значения `theme`, `desktop.show_icons` или `dock.pinned` из конфигурации, уберите соответственно `theme`, `desktop-icons` или `dock-pins` из секции `[desktop]` в `preferences.ini` при завершённой сессии. Значение `dock-pins` — список ID с экранированными переносами строк.

## Тестовые показатели

Запустите сессию с `AWESOME_DESKTOP_FIXTURE=1` либо установите `fixture = true`. Контролы Wi-Fi, звука и питания меняют тестовое состояние в памяти.

| Поле `fixture_data` | Содержимое |
| --- | --- |
| `cpu`, `ram`, `temperature` | Проценты CPU и RAM, температура в °C |
| `rx`, `tx` | Скорость приёма и передачи в байтах за секунду |
| `wifi`, `strength`, `ssid`, `networks` | Активность Wi-Fi, уровень сигнала в процентах, SSID и массив видимых сетей |
| `volume`, `muted` | Процент громкости и состояние mute |
| `battery`, `battery_status` | Процент заряда и статус, например `Charging`. `battery = false` имитирует отсутствие батареи |
| `profile` | `performance`, `balanced` или `power-saver` |

Порог начала перетаскивания окна или значка задаёт `drag_threshold` (по умолчанию 5 px). Ctrl+колесо на рабочем столе меняет размер всех значков. Выбранный размер и позиции сохраняются в `preferences.ini`.
