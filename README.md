# Альмера (Bortzhurnal)

iOS-приложение (SwiftUI + SwiftData, iOS 26+): бортжурнал автомобиля. Все данные хранятся только на телефоне.

## Сборка через GitHub Actions

Workflow `.github/workflows/build.yml` запускается на каждый пуш в `main` (или вручную: Actions → Build IPA → Run workflow).
Готовый `Bortzhurnal.ipa` лежит в артефакте **Bortzhurnal-ipa** и в Releases.

## Обновления через SideStore

Каждая сборка `main` публикуется в Releases вместе с файлом источника. В SideStore: Sources → «+» → вставь ссылку:

```
https://github.com/mavlitov98/bortzhurnal/releases/latest/download/apps.json
```

После этого новые версии появляются в SideStore сами, IPA переносить не нужно.
