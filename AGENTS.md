# Project Strike 0.1.0 (eski sürüm): ajan kuralları

Bu dosya bütün yapay zekâ araçları için ortak kaynaktır. Kural değişecekse burada değiştir.
İşe başlamadan önce `MEMORY.md` ve `ROADMAP.md` dosyalarını oku.

**Bu klasör eski sürümün kopyasıdır.** Geliştirme `../strike_godot` (0.2.0) içinde sürüyor. Kullanıcı açıkça bu klasörü söylemedikçe değişikliği oraya yap.

## Proje
- Godot 4.8 ile yazılmış birinci şahıs nişancı oyunu. Tipli GDScript, `gl_compatibility`.
- Hedef: Android arm64, dokunmatik. Klavye ve fare de çalışır.
- 4 mod: Free For All, Team Deathmatch, Conquest, Gun Game.
- 8 silah, 5 perk seçeneği, 3 bot zorluğu. Arayüz yalnızca İngilizce.
- Depar ve kayma var. Bomba İmha, satın alma, CT ve T karakterleri ve ayrıntılı ayarlar yok.

## Klasörler
| Yol | İçerik |
|---|---|
| `scripts/core/` | Autoload'lar: `Game` (mod, silah listesi, tuşlar, profil, ayarlar) ve `Sfx` |
| `scripts/match/match_controller.gd` | Doğuş, puan, hedefler, seri ödülleri, sonuç |
| `scripts/actors/` | `combatant.gd` ortak taban, `player.gd`, `bot.gd`, `soldier_rig.gd`, `view_model.gd`, `arm_ik.gd`, `grenade.gd` |
| `scripts/weapons/` | Silah verisi, mermi durumu, model |
| `scripts/world/` | `arena.gd` harita, `effects.gd` |
| `scripts/ui/` | Menü, HUD, mini harita, dokunmatik katman, yapımcılar |
| `data/weapons/` | 8 silah ayarı (`.tres`) |
| `tests/` | Otomatik testler, APK'ya girmez |

Silahlar: `ranger`, `hammer`, `wasp`, `breacher`, `longbow`, `bulwark` (birincil), `sidekick`, `marshal` (ikincil).

## Komutlar
Godot 4.8 stable gerekir. APK için Android dışa aktarma şablonları, JDK ve Android SDK da gerekir. İlk açılışta içe aktarma şart, çünkü `.godot/` bu kopyada yok.

```
godot --headless --path . --import
godot --headless --path . --fixed-fps 60 res://tests/asset_test.tscn
godot --headless --path . --fixed-fps 60 res://tests/smoke_test.tscn
godot --headless --path . --export-debug Android build/oldstrike-debug.apk
```

İki test de son satırda `RESULT: PASS` ya da `RESULT: FAIL` yazar.

## Kod kuralları
- Her değişken, parametre ve dönüş değeri tipli. Girinti tab.
- Kod, yorum ve arayüz metinleri İngilizce. Bu sürümde çeviri sistemi yok.
- Testlerde `Game.save_enabled` `false` olmalı.

## Sınırlar
- Bullet Force, SkillWarz / `skll` ya da başka bir ticari oyundan kod, model, doku veya ses alma.
- Dışarıdan alınan her varlığı `assets/licenses/CREDITS.md` ve `scripts/ui/credits.gd` içine kaynağıyla yaz.
- Anahtar, parola, token veya keystore dosyasını projeye koyma.
- `build/oldstrike-debug.apk` üzerine yazmadan önce kopyasını ayır.
- İstenmeden commit, push veya yayın yapma.
