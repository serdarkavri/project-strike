# STATE — Project Strike 0.1.0 (Godot 4.8 · Termux/Android)

- **Tarih:** 2026-12-20
- **Depo / Dal:** `serdarkavri/project-strike` (`main`)
- **Son Commit:** `dd1e116` — `Initial commit: Project Strike 0.1.0`
- **Motor / Hedef:** Godot 4.8 (`gl_compatibility`, 1280x720 `canvas_items/expand`), Android `arm64-v8a`

## Mevcut Çalışan Taban
- **Çekirdek:** `Settings` (55 CS2 ayarı) -> `Game` (4 mod: FFA, TDM, Conquest, Gun Game; 10 perk; `.bsp` tarama) -> `Sfx` (66 `.ogg` + 8 prosedürel WAV).
- **Savaş & Silahlar:** 11 silah (`data/weapons/*.tres`), modüler eklentiler (optik, namlu, lazer, 6 kamuflaj), `DroppedWeapon` yerden alma (katman 5).
- **1P / 3P & Fizik:** Ana kamera üzerinde shader-projeksiyonlu `ViewModel` (`use_fov_override`, `use_z_clip_scale=0.35`, `< 0.6 mm` hiza), `ArmIK`, 13 kemikli `PhysicalBoneSimulator3D` ragdoll (`_RagdollScaleFix`), aktif kanama/yenilenme.
- **HUD & Harita:** 8 bölgeli havuzlanmış HUD + dairesel radar, 6 aşamalı killstreak, 12 tuşlu `TouchControls`, `Depot` + CS:Source `css_killhouse.bsp` (`BspLoader`/`VtfLoader`).

## Son Test Durumu
- `res://tests/asset_test.tscn`: `RESULT: PASS` (0 sızıntı, 600 kare IK + 21 mipmap doğrulandı)
- `res://tests/smoke_test.tscn`: `RESULT: PASS` (4 mod + `css_killhouse.bsp` + kanama/killstreak)

## Aktif Görev (Tek Görev Disiplini)
- **Hedef:** Oturum hafıza yapısını (`CLAUDE.md`, `docs/STATE.md`, `docs/ROADMAP.md`, `.claude/skills/fps-combat-architect/SKILL.md`) depoya ekleyip ilk combat/hijyen görevini başlatmak.
- **Aktif Dosyalar:** `CLAUDE.md`, `docs/STATE.md`, `docs/ROADMAP.md`, `.claude/skills/fps-combat-architect/SKILL.md`

## Bilinen Riskler / Bekleyen Notlar
- `project.godot` içinde `config/name="Project Strike (4.8) (4.8)"` tekrarlı görünüyor (Faz 1'de temizlenecek).
- `export_presets.cfg` paket adı `org.strike.prototype`; kardeş 0.2.0 (`../strike_godot`) ile aynı telefonda yan yana kurulum için `org.strike.prototype.old` ayrımı değerlendirilmeli.
- `assets/characters/soldier.glb` ticari yayın öncesi parça lisans kontrolü gerektirir.

## Sonraki Adım
1. Yeni doküman ve skill dosyalarını yerel depoya koy, `git status -s` kontrol et ve commit at.
2. `docs/ROADMAP.md` Faz 1 veya Faz 2'den tek bir görev seçerek `Aktif Dosyalar` listesini o göreve daralt.
