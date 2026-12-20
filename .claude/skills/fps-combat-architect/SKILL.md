---
name: fps-combat-architect
description: CS:GO + Call of Duty Hibrit FPS (Project Strike 0.1.0, Godot 4.8, Termux/Android) için oturum akışı, combat mimarisi, dosya haritası, bilinen tuzaklar ve handoff şablonları.
---

# FPS Combat Architect — Project Strike 0.1.0 (Godot 4.8 · Termux/Android)

Bu beceri `serdarkavri/project-strike` deposunda düşük kota, sıfır unutma ve sıfır regresyon ile combat/oynanış geliştirme standardını belirler.

## 1. Oturum Başlangıç Protokolü

Her oturumda kod düzenlemeden önce sırayla çalıştır:

1. `docs/STATE.md` ve `docs/ROADMAP.md` dosyalarını oku.
2. Terminalde durum kontrolü yap:
   ```bash
   git status -s && git log -n 5 --oneline
   ```
3. Yalnızca `docs/STATE.md` içindeki **Aktif Dosyalar** listesini aç; gerekirse görevle doğrudan ilgili tek bir referans dosyası için `FILE_MEMORY.md` indeksine bak.
4. Yanıtın en üstüne otomatik Model + Effort başlığını yaz:
   `Model: <Model> | Effort: <Low / Medium / High> — <kısa gerekçe>`

### Effort Seçim Rehberi (Kota Koruması)
- **Low:** Doküman/STATE güncellemesi, küçük sabit ayarı, tek satırlık bugfix, dosya okuma.
- **Medium:** Tek bir script içinde combat/HUD/AI özelliği veya test ekleme.
- **High:** `ArmIK` / `ViewModel` / `PhysicalBoneSimulator3D` / `BspLoader` gibi çok dosyalı matematik veya fizik mimarisi değişiklikleri.

## 2. CS:GO + CoD Hibrit Combat Mimarisi (Dar Kapsam Haritası)

| Katman | Dosya | Sorumluluk |
|---|---|---|
| Çekirdek Ayar & Oyun | `scripts/core/settings.gd`, `game.gd`, `sfx.gd` | 55 CS2 ayarı, 11 silah kayıt defteri, 4 mod, 10 perk, havuzlanmış 3D/2D ses |
| Maç & Killstreak | `scripts/match/match_controller.gd` | Sayaç, doğuş seçimi, Conquest/Gun Game, 6 killstreak, 12'li `DroppedWeapon` havuzu |
| Savaş Tabanı | `scripts/actors/combatant.gd` | Can/Hardcore(60 HP), yayılma/bloom, FMJ (0.65 m), vuruş bölgesi, tagging, aktif kanama/yenilenme |
| 1P Kontrol & Hareket | `scripts/actors/player.gd` | `SLIDE_SPEED=10.5`, `SLIDE_JUMP_SPEED=8.8`, aim punch, follow-recoil, pickup taraması (katman 5) |
| 1P Kollar & IK | `scripts/actors/view_model.gd`, `arm_ik.gd` | `use_fov_override` + `use_z_clip_scale=0.35`, `< 0.6 mm` iron-sight/optik hiza, Mixamo 2-kemik IK |
| 3P Asker & Ragdoll | `scripts/actors/soldier_rig.gd`, `bot.gd` | 13 kemikli `PhysicalBoneSimulator3D` + `_RagdollScaleFix`, `NavigationAgent3D` bot AI |
| Silah & Eklenti | `scripts/weapons/weapon_data.gd`, `weapon_state.gd`, `weapon_model.gd`, `attachment_data.gd` | Statik silah verisi, eklenti çarpanları, Picatinny optik/lazer/susturucu soketleri |
| Efekt & Harita | `scripts/world/effects.gd`, `arena.gd`, `bsp_loader.gd`, `vtf_loader.gd` | 240 FPS sıfır-tahsisatlı efekt havuzları, Depot + CS:Source VBSP v19/20/21 |
| HUD & Dokunmatik | `scripts/ui/hud.gd`, `hud_overlay.gd`, `minimap.gd`, `touch_controls.gd` | 8 bölgeli havuzlanmış HUD, CS2 dinamik nişangâh, dairesel radar, 12 tuşlu dokunmatik |

## 3. Değişmez Kurallar ve Bilinen Tuzaklar

- **Autoload ve Fizik Katmanları:** `project.godot` içindeki `Settings -> Game -> Sfx` sırasını ve `1=world, 2=actors, 3=projectiles, 4=ragdoll, 5=pickups` katmanlarını bozma (`WORLD_MASK=1`, `SHOT_MASK=1|2`, pickup maskesi `16`).
- **60 Hz / Titreme Koruması:** `physics_interpolation=false` varsayılanı korunur; `ViewModel` `_process()` içinde ekran yenileme hızıyla güncellenir.
- **Ragdoll Ölçek Düzeltmesi (`soldier_rig.gd`):** `Armature_100` (`0.01` ölçek) nedeniyle `PhysicalBoneSimulator3D` sonrası `_RagdollScaleFix` çalışmalıdır; uyutma için `PhysicsServer3D.body_set_state(..., BODY_STATE_SLEEPING, ...)` kullan.
- **Sıfır Bellek/Kaynak Sızıntısı:**
  - `match_controller.gd`: Zamanlanmış hava saldırıları için `await create_timer()` yerine `_pending_strikes` kullan.
  - `sfx.gd`: `stop_all()` hem `voice.stop()` hem `voice.stream = null` yapar; `_exit_tree()` `_streams`'i temizler.
  - `hud.gd`: `_exit_tree()` içinde `Settings.applied` sinyal bağlantısını çöz; killfeed/bonus satırlarını havuzla.
- **Dokunmatik ADS Kilidi (`touch_controls.gd`):** Ölümde veya `player.weapon().is_reloading()` başladığında `_aim_locked` sıfırlanmalıdır.
- **BSP Sarım ve Paketleme:** `bsp_loader.gd` saat yönü üçgen sarımını zorlar; `export_presets.cfg` içinde `include_filter="*.bsp"` mutlaka kalmalıdır.
- **İzolasyon:** `../strike_godot` (0.2.0), `old1st/` ve `build/oldstrike-debugv1.apk` dokunulmazdır.

## 4. Termux / Headless Doğrulama ve APK Akışı

Her değişiklikten sonra iki test de `RESULT: PASS` vermelidir (testlerde `Game.save_enabled = false` ve `Settings.save_enabled = false` zorunludur):

```bash
godot --headless --path . --import
godot --headless --path . --fixed-fps 60 res://tests/asset_test.tscn
godot --headless --path . --fixed-fps 60 res://tests/smoke_test.tscn
```

Android APK dışa aktarma (önce mevcut `build/oldstrike-debug.apk` yedeğini al):

```bash
godot --headless --path . --export-debug Android build/oldstrike-debug.apk
```

## 5. Oturum Devir (Handoff) Şablonu

Çalışan her adımdan sonra:
1. `docs/STATE.md` dosyasını **en fazla 50 satır** olacak şekilde güncelle (yalnızca güncel commit, test durumu, aktif tek görev, aktif dosyalar, açık riskler ve sonraki adım).
2. Tamamlanan görevi `docs/ROADMAP.md` içinde `[x]` yap.
3. Tek satırlık `git commit` komutu öner (kullanıcı istemeden çalıştırma):
   ```bash
   git add <degisen_dosyalar> docs/STATE.md docs/ROADMAP.md && git commit -m "feat(<alan>): <kisa ozet>"
   ```
