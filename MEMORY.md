# Proje hafızası: Project Strike 0.1.0 (eski sürüm)

> **Dosya bazlı hafıza:** Projedeki her bir dosyanın görevi, sinyalleri, bağımlılıkları ve tuzakları için [FILE_MEMORY.md](FILE_MEMORY.md) dosyasına bak.

## Durum (17 Aralık 2026)
- Bu klasör `0.1.0` kopyasıdır; kardeş `../strike_godot` (`0.2.0`) klasörüne dokunulmaz.
- Güncel özellikler (`gd.html` mimarisi + harici varlıklar + CS:Source desteği):
  - **11 silah:** `ranger`, `lr300`, `hammer`, `scar_h`, `wasp`, `scorpion`, `breacher`, `longbow`, `bulwark`, `sidekick`, `marshal` (8 orijinal silah `old1st` 2048px tek materyalli `.glb` + PBR dokuları ve tutuş ölçüleriyle; `lr300`, `scar_h`, `scorpion` Sketchfab CC BY 4.0).
  - **Modüler eklentiler & yerden alma:** Optik (`iron`, `coyote`, `holo`, `acog`), namlu (`suppressor`, `muzzle_brake`), ray (`laser_green`, `laser_red` canlı lazer ışını), 6 kamuflaj; ölümden düşen silaha `E` / `PICKUP` ile geçiş.
  - **CS2 ayarları (`Settings` autoload):** 55 kalıcı ayar (`user://settings.cfg`), canlı önizlemeli nişangâh özelleştirici, ana kamera üzerinde `use_fov_override` + `use_z_clip_scale=0.35` shader projeksiyonlu viewmodel (dünya FOV `75°` / `60°..120°`, viewmodel FOV `75°` / `55°..85°`) & X/Y/Z ofsetleri, `Low..240 FPS Comp` grafik önayarları, ses kanalları (`Master`/`World`/`UI`), dokunmatik ölçek/opaklık, Hardcore modu (60 HP, HUD gizli).
  - **Doku & Görüntü Kalitesi:** Tüm 21 arena dokusunda + 8 orijinal 2048px silah / karakter normal & ORM haritalarında ETC2/ASTC yüksek kalite mipmap açık (`roughness/mode=0`), mobil güneş gölge haritası `2048px` (`shadow_bias=0.03`), `Depot` sıcak `floor` + `concrete` duvarlar, kol/silah materyali `old1st` parametreleriyle (`metallic=0.45`, kol `roughness=0.78`, `normal_scale=1.45` damar kabartması ve ten kontrastı korunur), tüm 11 silah `< 0.6 mm` iron-sight + açık pencereli optik hizalı.
  - **CS2 fiziksel ragdoll ve kanama:** 13 kemikli `PhysicalBoneSimulator3D` (`soldier_rig.gd`, `0.01` iskelet ölçeğine uyarlı metre kapsülleri + `_RagdollScaleFix` kemik poz ortonormalizasyonu), bölge itkisi, otomatik uyutma, zemin kan havuzu; yaralıyken aktif 3D + ekran kenarı kanaması (`is_bleeding()`) ve can yenileme başladığı an kanamanın durması (`is_regenerating()`).
  - **Oynanış & HUD:** 4 mod (`FFA`, `TDM`, `Conquest`, `Gun Game`), 10 perk, 6 aşamalı killstreak (`UAV`, `Counter-UAV`, `Haste`, `Airstrike`, `Super Soldier`, `Tactical Nuke`), Bullet Force 8 bölgeli havuzlanmış HUD + dairesel radar (`N/E/S/W`, `NO SIGNAL` karartma).
  - **Counter-Strike: Source `.bsp` + `.vtf` desteği:** `BspLoader` (VBSP v19/v20/v21, dünya fırçaları, displacement, gömülü PAK `.vmt`/`.vtf`, CT/T doğuşları, bomba/rehine noktaları) ve özgün `assets/maps/css_killhouse.bsp`.
- Testler (`asset_test.tscn` ve `smoke_test.tscn`): Her iki başsız test de `RESULT: PASS (0 failures)` veriyor; 600 kare viewmodel IK kilidi, 21 arena mipmap doğrulaması ve `Sfx._exit_tree()` temizliği ile çıkışta 0 ObjectDB / kaynak sızıntısı doğrulanmıştır.
- APK: `build/oldstrike-debug.apk` (`include_filter="*.bsp"` ile `css_killhouse.bsp` dahil edilerek derlendi). Orijinal ilk sürüm APK yedeği `build/oldstrike-debugv1.apk` (99 MB) ve saf ilk sürüm kaynak projesi `old1st/` (`.gdignore` ile izole, bağımsız çalışır) klasör içinde korunuyor.

## Neden `0.2.0` (`../strike_godot`) ayrı sürüyor
- `0.2.0` tarafında CT/T modelleri, satın alma/ekonomi ve Bomba İmha kuralları ayrı mimariyle geliştirilir.
- İki sürümün `scripts/` dosyaları aynı adlarla farklı içerik taşır; birinden diğerine dosya kopyalanmaz.

## Tuzaklar
- **Android paket adı:** `export_presets.cfg` içinde `org.strike.prototype` kullanıldığı için `0.2.0` ile aynı telefona yan yana kurulursa çakışır; yan yana kurulum için `org.strike.prototype.old` yapılmalıdır.
- **Test güvenliği:** Başsız testlerde `Game.save_enabled = false` ve `Settings.save_enabled = false` zorunludur.
- **Sınırlar:** `assets/characters/soldier.glb` birkaç parçadan derlenmiştir; ticari yayından önce lisans kontrolü gerekir. Ticari oyunlardan varlık/kod alınmaz. Hiçbir API tokeni veya keystore projeye yazılmaz.
