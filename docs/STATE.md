# STATE — Project Strike 0.1.0 (Godot 4.8 · Termux/Android)

- **Tarih:** 2026-12-20
- **Depo / Dal:** `serdarkavri/project-strike` (`main`)
- **Son Commit:** `fa3b814` (ragdoll itki çalışması henüz commit edilmedi)
- **Motor / Hedef:** Godot 4.8 (`gl_compatibility`, 1280x720 `canvas_items/expand`), Android `arm64-v8a`

## Mevcut Çalışan Taban
- **Çekirdek:** `Settings` (63 ayar; parlaklık, otomatik ateş, nişan yardımı, jiroskop, sol ateş tuşu, hitmarker, HUD saydamlığı dahil) -> `Game` (4 mod: FFA, TDM, Conquest, Gun Game; 10 perk; `.bsp` tarama) -> `Sfx` (67 `.ogg` + 8 prosedürel WAV).
- **Savaş & Silahlar:** 11 silah (`data/weapons/*.tres`), modüler eklentiler (optik, namlu, lazer, 6 kamuflaj), `DroppedWeapon` yerden alma (katman 5).
- **1P / 3P & Fizik:** Ana kamera üzerinde shader-projeksiyonlu `ViewModel`, `ArmIK`, aktif kanama/yenilenme. Karakter klipleri Mixamo Pro Rifle Pack'ten (`tools/build_anims.gd` ile `soldier_anims.res`): 8 yönlü yürüme/koşma/depar/çömelme, 6 ölüm klibi. Her ölüm Jolt ragdoll (15 gövde); animasyon hızı ve aktör hızının %85'i (en çok 6.5 m/s) devralınır, vurulan kemiğe silah gücüne göre itki ve bölgeye göre dönme verilir. `Death_*` klipleri yalnızca ragdoll kapalıyken (Low ön ayar) oynar. Botlar kemik-kapsül hitbox'larıyla vurulur (kafa/göğüs/karın/kol/bacak çarpanları). Ölü gövde yarasından kan fışkırtır, Gilla atlasıyla zemine sıçrar. Kafaya 2. isabette kask kopar. Koşma klibi `Rifle Run.fbx`; bot hızı 4.3. Takımlar: siyah (takım 0) ve yeşil (takım 1) üniforma.
- **HUD & Harita:** CS2 köşe düzeni (masaüstü) / alt orta satır (dokunmatik) can ve mermi panelleri, dairesel radar, 6 aşamalı killstreak, 13 tuşlu `TouchControls` (sol ateş tuşu), ana menüde 3D lobi (`scripts/ui/menu_backdrop.gd`), `Depot` + CS:Source `css_killhouse.bsp` (`BspLoader`/`VtfLoader`).

## Son Test Durumu
- `asset_test.tscn` ve `smoke_test.tscn`: `RESULT: PASS (0 failures)` (2026-12-21, CS2 kan sonrası).
- Çıkışta `ObjectDB` sızıntı uyarısı (~140 nesne, yalnızca Ogg ses akışları; kan sistemi sızdırmıyor) sürüyor; özgün kodda da vardı, nedeni araştırılmadı.

## Aktif Görev (Tek Görev Disiplini)
- **Hedef (kodlandı, testler PASS, cihazda denenmedi):** CS2 tarzı baloncuksuz kan. `Effects.splat_atlas()` `_ready` içinde bir kez 2x2 hücreli 512 px `ImageTexture` boyar (4 varyasyon x 256 px, sabit tohum, ~0.5 sn masaüstü): 0-1 ince keskin atardamar kolları + kopuk uydu damlalar, 2-3 düzensiz kenarlı zemin havuzu; alfa eşiklenir (keskin kenar). Gilla atlası artık yüklenmiyor (`SPLATS_PATH` silindi). `blood_pool` yalnızca 2-3 hücresini kullanır.
- **Kuruma:** `WET_TINT` koyu vişne, `WET_ROUGHNESS` 0.18 -> `DRY_TINT` mat kahverengi-gri, `DRY_ROUGHNESS` 0.9, alfa 1.0 -> 0.86; her leke 10-15 sn (`DRY_TIME_MIN/MAX`) içinde kurur. Duvar sızıntısı dokusu düzensiz kenarlı, sivri uçlu.
- **Parçacıklar:** `blood`, `blood_gush`, `blood_drip`, `blood_jet` artık `_streaks()` (dar quad + `streak_texture()`, `particle_flag_align_y`, hıza hizalı ince şerit). `mist`, `mist_fine` yuvarlak soft doku yerine `spray_texture()` (keskin mikro damlalar).
- **Aktif Dosya:** `scripts/world/effects.gd`

## Bilinen Riskler / Bekleyen Notlar
- Fizik motoru `Jolt Physics` oldu. Godot Physics'te koni eklemleri patlıyor; geri alınırsa ragdoll bozulur.
- Kullanıcı oyunu `/storage/emulated/0/Download/project-strike` kopyasından çalıştırıyor; değişen dosyalar oraya da kopyalanmalı. Android editör dış değişiklikleri kendiliğinden taramıyor: yeni `class_name` ve yeni varlıklar kayıtsız kalır. Yeni script'ler `preload` ile yolundan yüklenmeli, yeni varlıklar `ResourceLoader.exists` ile geri dönüşlü yüklenmeli.
- Harita klasörü `/storage/emulated/0/Download/strike_maps` yok; ClientMod haritaları `Download/X/cm/maps` altında. `clientmod_base/*.vpk` içindeki materyaller okunmuyor (VPK desteği yok), o adlar Poly Haven yedeğine düşer.
- Slayt kaldırıldı (kullanıcı isteği): crouch yalnızca çömeltir ve koşuyu bitirir; `SLIDE_*`, `slide_enabled` ve slayt animasyonu silindi. Botlar savaşta (hedef >7 m) %35 ihtimalle çömelir, hızları x0.55.
- Botlar koşarken artık daha dağınık, dururken daha keskin atıyor (`current_spread`); zorluk dengesi cihazda izlenmeli.
- Jiroskop yönü cihazda doğrulanmadı; ters gelirse `player.gd` `_gyro_look` işaretleri çevrilmeli.
- Animasyonlar yeniden üretilecekse: `godot --headless --path . --script tools/build_anims.gd -- <Pro Rifle Pack fbx klasörü>`.
- `asset_test` içindeki `matches do not leak objects` kontrolü ara sıra ±70 nesne oynayıp düşüyor (iki test aynı anda koşunca görüldü); tek başına geçiyor.
- Blood atlas (Gilla) ve kovan sesi lisansı belirsiz; yayından önce doğrulanmalı. fxelements kanı indirilemedi (e-posta kaydı istiyor), kullanılmadı.
- Namlu dumanı sürekli yayıcıyla yapılmamalı: doğmamış parçacıklar namluda siyah top olarak çiziliyor.
- `project.godot` içinde `config/name="Project Strike (4.8) (4.8)"` tekrarlı görünüyor (Faz 1'de temizlenecek).
- `export_presets.cfg` paket adı `org.strike.prototype`; kardeş 0.2.0 (`../strike_godot`) ile aynı telefonda yan yana kurulum için `org.strike.prototype.old` ayrımı değerlendirilmeli.
- `assets/characters/soldier.glb` ticari yayın öncesi parça lisans kontrolü gerektirir.

## Sonraki Adım
1. Cihazda ölümler denenecek: depar ölümü, longbow/marshal kafa, breacher yakın, el bombası/airstrike fırlatması. Fazla/az gelirse `WEAPON_KNOCK`, `ZONE_RESPONSE`, `BLAST_KNOCK` ayarlanır. Longbow, LR300, Hammer nişanı hâlâ bekliyor.
2. Onaydan sonra commit; ardından `docs/ROADMAP.md` içinden tek görev seçilecek.
