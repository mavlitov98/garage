"""Источник для SideStore: apps.json со ссылкой на IPA из релиза.

Версия, сборка и идентификатор берутся из самого IPA: SideStore сверяет их при установке.
Запуск: make_source.py <ipa> <owner/repo> <tag> <описание> <куда записать>
"""
import datetime
import json
import os
import plistlib
import sys
import zipfile

ipa, repo, tag, notes, out = sys.argv[1:6]
with zipfile.ZipFile(ipa) as z:
    info = plistlib.loads(z.read("Payload/Garage.app/Info.plist"))

version = info["CFBundleShortVersionString"]
url = f"https://github.com/{repo}/releases/download/{tag}/Garage.ipa"
date = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
size = os.path.getsize(ipa)
# Ссылка привязана к тегу: новая версия даёт новый адрес, и SideStore не держит старую картинку из кэша
icon = f"https://raw.githubusercontent.com/{repo}/{tag}/Resources/Assets.xcassets/AppIcon.appiconset/icon.png"
about = "Журнал автомобилей: заправки, обслуживание, расходы, шины и документы. Данные хранятся только на телефоне."

source = {
    "name": "Гараж",
    "identifier": "local.garage.source",
    "iconURL": icon,
    "apps": [{
        "name": info["CFBundleDisplayName"],
        "bundleIdentifier": info["CFBundleIdentifier"],
        "developerName": "Garage",
        "subtitle": "Журнал ваших машин",
        "localizedDescription": about,
        "iconURL": icon,
        "tintColor": "ECEDEE",
        "versions": [{
            "version": version,
            "buildVersion": info["CFBundleVersion"],
            "date": date,
            "localizedDescription": notes,
            "downloadURL": url,
            "size": size,
            "minOSVersion": info["MinimumOSVersion"],
        }],
        # Те же сведения в старом формате, для версий SideStore без поддержки versions
        "version": version,
        "versionDate": date,
        "versionDescription": notes,
        "downloadURL": url,
        "size": size,
        "appPermissions": {
            "entitlements": ["com.apple.security.application-groups"],
            "privacy": {k: v for k, v in info.items() if k.endswith("UsageDescription")},
        },
    }],
    "news": [],
}
with open(out, "w", encoding="utf-8") as f:
    json.dump(source, f, ensure_ascii=False, indent=2)
print(f"{version} ({info['CFBundleVersion']}), {size} байт, {url}")
