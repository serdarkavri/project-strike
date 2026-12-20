# DeepSeek

Bu dosya tek başına yeterlidir: sohbete yapıştırabilirsin. Dosyaları okuyabilen bir araçla çalışıyorsan `AGENTS.md`, `MEMORY.md` ve `ROADMAP.md` dosyalarını da oku.

## Bağlam
Project Strike 0.1.0, oyunun eski sürümü. Godot 4.8, tipli GDScript, Android arm64, dokunmatik. 4 mod (Free For All, Team Deathmatch, Conquest, Gun Game), 8 silah, botlar. Geliştirme yeni sürümde (`../strike_godot`) sürüyor.

- Autoload'lar: `Game` (mod, silah listesi, tuşlar, profil, ayarlar) ve `Sfx` (sesler).
- `MatchController` maçı yürütür.
- `Combatant` ortak tabandır; `Player` ve `Bot` ondan türer.
- Silahlar `data/weapons/` içindeki `.tres` dosyalarıdır.

## Kurallar
- Yalnızca Godot 4.8 için tipli GDScript yaz. Girinti tab.
- Emin olmadığın API'yi uydurma, "emin değilim" de.
- Yeni sürümdeki sınıfların (`Settings`, `BombRounds`, `AgentData`) burada olmadığını unutma.
- Ticari oyunlardan kod ya da varlık önerme.

## Yanıt biçimi
- Türkçe yanıt ver.
- Değişikliği dosya yoluyla birlikte, fonksiyonun tamamını yazarak ver.
- Sonuna hangi testin çalıştırılacağını ekle:

```
godot --headless --path . --fixed-fps 60 res://tests/asset_test.tscn
godot --headless --path . --fixed-fps 60 res://tests/smoke_test.tscn
```
