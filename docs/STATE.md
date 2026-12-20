# STATE — Project Strike 0.1.0 (Godot 4.8 · Termux/Android)

- **Tarih:** 2026-12-20
- **Depo / Dal:** `serdarkavri/project-strike` (`main`)
- **Son Commit:** `e686586` (aşağıdaki çalışma henüz commit edilmedi)
- **Motor / Hedef:** Godot 4.8 (`gl_compatibility`, 1280x720 `canvas_items/expand`), Android `arm64-v8a`

## Mevcut Çalışan Taban
- **Çekirdek:** `Settings` (55 CS2 ayarı) -> `Game` (4 mod: FFA, TDM, Conquest, Gun Game; 10 perk; `.bsp` tarama) -> `Sfx` (67 `.ogg` + 8 prosedürel WAV).
- **Savaş & Silahlar:** 11 silah (`data/weapons/*.tres`), modüler eklentiler (optik, namlu, lazer, 6 kamuflaj), `DroppedWeapon` yerden alma (katman 5).
- **1P / 3P & Fizik:** Ana kamera üzerinde shader-projeksiyonlu `ViewModel`, `ArmIK`, aktif kanama/yenilenme. Karakter klipleri Mixamo Pro Rifle Pack'ten (`tools/build_anims.gd` ile `soldier_anims.res`): 8 yönlü yürüme/koşma/depar/çömelme, 6 ölüm klibi. Her ölüm Jolt ragdoll (15 gövde); animasyon hızı devralınır, vurulan kemiğe itki verilir. `Death_*` klipleri yalnızca ragdoll kapalıyken (Low ön ayar) oynar. Botlar kemik-kapsül hitbox'larıyla vurulur (kafa/göğüs/karın/kol/bacak çarpanları). Ölü gövde yarasından kan fışkırtır, Gilla atlasıyla zemine sıçrar. Kafaya 2. isabette kask kopar. Koşma klibi `Rifle Run.fbx`; bot hızı 4.3. Takımlar: siyah (takım 0) ve yeşil (takım 1) üniforma.
- **HUD & Harita:** 8 bölgeli havuzlanmış HUD + dairesel radar, 6 aşamalı killstreak, 12 tuşlu `TouchControls`, `Depot` + CS:Source `css_killhouse.bsp` (`BspLoader`/`VtfLoader`).

## Son Test Durumu
- `asset_test.tscn` ve `smoke_test.tscn`: `RESULT: PASS` (0 failures).
- Çıkışta bazı koşularda `ObjectDB` sızıntı uyarısı görülüyor. Uyarı özgün kodda da vardı; nedeni araştırılmadı.

## Aktif Görev (Tek Görev Disiplini)
- **Hedef:** Hepsi ragdoll ölüm, hitbox, kan, kask kopması, namlu ısınma/duman, kovan sesi, Rifle Run. Kod ve testler bitti, cihazda denenmesi bekliyor.
- **Aktif Dosyalar:** `tools/build_anims.gd`, `assets/characters/soldier_anims.res`, `scripts/actors/{soldier_rig,helmet_split,bot,combatant}.gd`, `scripts/world/effects.gd`, `scripts/weapons/weapon_model.gd`, `tests/{asset,smoke}_test.gd`

## Bilinen Riskler / Bekleyen Notlar
- Fizik motoru `Jolt Physics` oldu. Godot Physics'te koni eklemleri patlıyor; geri alınırsa ragdoll bozulur.
- Kullanıcı oyunu `/storage/emulated/0/Download/project-strike` kopyasından çalıştırıyor; değişen dosyalar oraya da kopyalanmalı.
- Animasyonlar yeniden üretilecekse: `godot --headless --path . --script tools/build_anims.gd -- <Pro Rifle Pack fbx klasörü>`.
- `asset_test` içindeki `matches do not leak objects` kontrolü ara sıra ±70 nesne oynayıp düşüyor (iki test aynı anda koşunca görüldü); tek başına geçiyor.
- Blood atlas (Gilla) ve kovan sesi lisansı belirsiz; yayından önce doğrulanmalı. fxelements kanı indirilemedi (e-posta kaydı istiyor), kullanılmadı.
- Namlu dumanı sürekli yayıcıyla yapılmamalı: doğmamış parçacıklar namluda siyah top olarak çiziliyor.
- `project.godot` içinde `config/name="Project Strike (4.8) (4.8)"` tekrarlı görünüyor (Faz 1'de temizlenecek).
- `export_presets.cfg` paket adı `org.strike.prototype`; kardeş 0.2.0 (`../strike_godot`) ile aynı telefonda yan yana kurulum için `org.strike.prototype.old` ayrımı değerlendirilmeli.
- `assets/characters/soldier.glb` ticari yayın öncesi parça lisans kontrolü gerektirir.

## Sonraki Adım
1. Cihazda koşma/yürüme yönleri, ölümler, silah düşmesi ve renkler denenecek; Longbow, LR300, Hammer nişanı hâlâ bekliyor.
2. Onaydan sonra commit; ardından `docs/ROADMAP.md` içinden tek görev seçilecek.
