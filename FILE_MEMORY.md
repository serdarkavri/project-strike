# Proje Dosya Hafızası (`FILE_MEMORY.md`) — Project Strike `0.1.0`

Bu dosya, `strikeold/` projesi altındaki **elle oluşturulan / projeye ait her dosyanın** görevini, ana sınıflarını/sinyallerini, bağımlılıklarını ve değiştirirken dikkat edilmesi gereken tuzakları tek bir yerde tutar.

> **Motor meta dosyaları notu:** Godot 4.8 tarafından otomatik üretilen `.godot/` önbellek klasörü, `*.uid` kimlik dosyaları ve `*.import` kaynak içe aktarma ayar dosyaları bu listeden hariç tutulmuştur; her kod ve varlık dosyasının yanında otomatik olarak bulunurlar.

---

## 1. Proje Kökü: Yapılandırma, Belgeler ve Ajan Dosyaları

### `project.godot`
- **Ne işe yarar:** Godot 4.8 ana proje yapılandırma dosyası.
- **Sınıf / Ana Bileşenler:** `config/name="Project Strike"`, `config/version="0.1.0"`, `run/main_scene="res://scenes/main_menu.tscn"`, `gl_compatibility` oluşturucu (desktop + mobile), `import_etc2_astc=true`, `directional_shadow/size.mobile=2048`, `msaa_3d=1`, `common/physics_ticks_per_second=60`, `common/physics_interpolation=false`, `viewport=1280x720` (`canvas_items`/`expand`, yatay el konsolu yönü `4`).
- **Autoload sırası:** `Settings` -> `Game` -> `Sfx` (kritik: `Sfx` ve `Game`, `Settings` üzerine yaslanır).
- **Fizik katmanları:** `1=world`, `2=actors`, `3=projectiles`, `4=ragdoll`, `5=pickups`.
- **Bağlantılar:** Tüm sahneler, fizik maskeleri ve autoload'lar buradan okunur.
- **Hafıza & Tuzaklar:** Katman numaralarını veya `Settings -> Game -> Sfx` autoload sırasını değiştirmek ışın taramalarını (`Combatant`, `Player`, `Grenade`, `DroppedWeapon`, `SoldierRig`) bozar.

### `export_presets.cfg`
- **Ne işe yarar:** Android `arm64-v8a` APK dışa aktarma şablonu.
- **Sınıf / Ana Bileşenler:** `export_filter="all_resources"`, `include_filter="*.bsp"`, `exclude_filter="tests/*,old1st/*"`, `export_path="build/oldstrike-debug.apk"`, `package/unique_name="org.strike.prototype"`, `version/code=1`, `version/name="0.1.0"`, `architectures/arm64-v8a=true`, `screen/immersive_mode=true`.
- **Bağlantılar:** `build/oldstrike-debug.apk` üretiminde Godot CLI tarafından okunur; `include_filter="*.bsp"` sayesinde `assets/maps/*.bsp` dosyaları APK paketine dahil edilir.
- **Hafıza & Tuzaklar:** `package/unique_name="org.strike.prototype"` kardeş `../strike_godot` (0.2.0) ile aynıdır; aynı cihaza yan yana kurulacaksa `org.strike.prototype.old` olarak ayrıştırılmalıdır. `include_filter="*.bsp"` silinirse gömülü CS:Source haritası APK içinde bulunamaz.

### `icon.svg`
- **Ne işe yarar:** Uygulama başlatıcı / pencere simgesi (`128x128` SVG, koyu `#12161d` zemin üzerine turuncu `#ff8a1f` nişangâh).
- **Bağlantılar:** `project.godot` (`config/icon="res://icon.svg"`).

### `.nomedia`
- **Ne işe yarar:** Android medya tarayıcısının `strikeold/` altındaki `.ogg`, `.png`, `.jpg` varlıklarını telefon galerisine/müzik listesine eklemesini engeller.
- **Hafıza & Tuzaklar:** Boş dosyadır, silinmemelidir.

### `.gitignore`
- **Ne işe yarar:** Git sürüm kontrolünün motor önbelleğini (`.godot/`), derlenen ikili çıktı klasörünü (`build/`) ve imzalama anahtarlarını (`*.keystore`) izlemesini engeller.
- **Hafıza & Tuzaklar:** Keystore dosyaları asla repoya veya proje içine eklenmemelidir.

### `AGENTS.md`
- **Ne işe yarar:** Tüm yapay zekâ araçları için ortak proje kuralları, klasör haritası, Godot 4.8 test/export komutları, tipli GDScript/tab girinti kuralları ve ticari oyun/lisans/gizli anahtar sınırları.
- **Hafıza & Tuzaklar:** `../strike_godot` klasörüne dokunmama kuralı ve `Game.save_enabled = false` test zorunluluğu buradadır.

### `MEMORY.md`
- **Ne işe yarar:** Proje genel durumu, 0.1.0 mimari özeti, çözülmüş tuzaklar, test/APK durumu ve `FILE_MEMORY.md` işaretçisi.
- **Bağlantılar:** `CLAUDE.md`, `GEMINI.md`, `DEEPSEEK.md`, `OPENCODE.md` tarafından referans alınır.

### `FILE_MEMORY.md`
- **Ne işe yarar:** Bu dosya; projedeki her dosya için ayrı teknik hafıza kataloğu.

### `ASSET_IMPORT_GUIDE.md`
- **Ne işe yarar:** Mixamo animasyonları (`soldier_anims.res`), Sketchfab `ThatJamGuy` silah `.glb`'leri (`-Z` namlu, `Mag`/`Bolt` düğüm adları), Poly Haven 1K PBR dokular (`_color/_normal/_orm`) ve itch.io propları için çevrimdışı ekleme/ölçekleme rehberi.

### `CLAUDE.md`
- **Ne işe yarar:** Claude Code aracı için Türkçe yanıt ve eski sürüm uyarı yönergesi (`@AGENTS.md`, `@MEMORY.md`).

### `GEMINI.md`
- **Ne işe yarar:** Gemini CLI aracı için Türkçe yanıt ve Godot 3 sözdizimi (`yield`, `export var`, `KinematicBody`) yasağı yönergesi (`@AGENTS.md`, `@MEMORY.md`).

### `DEEPSEEK.md`
- **Ne işe yarar:** DeepSeek sohbetleri için tek dosyalık kısa bağlam özeti ve Godot 4.8 test komutları.

### `OPENCODE.md`
- **Ne işe yarar:** OpenCode aracı için `opencode.json` talimatı ve ikili (`.glb`, `.png`, `.ogg`, `.res`) dosyaları metin olarak açmama kuralı.

### `gd.html`
- **Ne işe yarar:** "Bullet Force — Godot 4 Teknik Analiz ve Mimari Raporu" başlıklı HTML tasarım dokümanı (5.0 MB, gömülü şema görselleri içerir). 8 bölgeli HUD, 6 aşamalı killstreak, 240 FPS havuzlama, silah eklentileri ve CS2 ayar ekranı tasarımı buradan uyarlanmıştır.
- **Hafıza & Tuzaklar:** Kaynak tasarım belgesidir; oyun çalışma zamanında yüklenmez, yalnızca referanstır.

---

## 2. Çekirdek Autoload Scriptleri (`scripts/core/`)

### `scripts/core/settings.gd`
- **Ne işe yarar:** `Settings` autoload tekil yöneticisi. 55 adet kalıcı ayarı (`user://settings.cfg`) yönetir: CS2 nişangâh (stil, renk, uzunluk, kalınlık, boşluk, nokta, kontur, alfa, T-stili, follow-recoil, ADS görünürlüğü), varsayılan dünya FOV (`75°`), viewmodel shader FOV (`75°`, `55°..85°` aralığı) ve X/Y/Z ofsetleri, grafik önayarları (`Low..240 FPS Comp`, çözünürlük ölçeği, MSAA, gölge, FPS sınırı, VSync, parçacık, iz, ragdoll, sis), ses veri yolları, kontrol hassasiyeti ve HUD/Hardcore mod seçenekleri.
- **Sınıf / Ana Bileşenler:** `signal changed(key)`, `signal applied`; `apply_all()`, `apply_crosshair_preset()`, `apply_graphics_preset()`, `crosshair_color()`, `reset_defaults()`, `load_settings()`, `save_settings()`.
- **Bağlantılar:** `Hud`, `HudOverlay`, `Arena`, `Player`, `ViewModel`, `Sfx`, `SettingsMenu`, `CrosshairPreview`, `TouchControls`, `Minimap`.
- **Hafıza & Tuzaklar:** `apply_all()` başsız (`--headless` / `DisplayServer.get_name() == "headless"`) ortamda pencere/VSync çağrılarından kaçınır. `physics_interpolation` varsayılan olarak `false` tutulur (60 Hz iskelet vs ekran yenileme titremesini önlemek için). Testlerde `Settings.save_enabled = false` yapılmalıdır.

### `scripts/core/game.gd`
- **Ne işe yarar:** `Game` autoload'u. Oyun modlarını (`FREE_FOR_ALL`, `TEAM_DEATHMATCH`, `CONQUEST`, `GUN_GAME`), 10 perk'i (`NONE..UNDETECTABLE`), 11 silah kayıt defterini (`WEAPONS` ve `GUN_GAME_LADDER`), eklenti sözlüklerini (`primary_attachments`, `secondary_attachments`), çoklu harita taramasını (`list_maps()` -> `depot` + `res://assets/maps`, `user://maps`, `/storage/emulated/0/Download/strike_maps` içindeki `.bsp`'ler), profil kalıcılığını (`user://profile.cfg`) ve varsayılan girdi eylemlerini (`_setup_input()`, `pickup` [E], `killstreak` [4], `slot_primary` [1], `slot_secondary` [2] dahil) kurar.
- **Sınıf / Ana Bileşenler:** `enum Mode`, `enum Perk`, `WEAPONS: Array[WeaponData]`, `list_maps()`, `weapon()`, `weapons_in_slot()`, `attachments_for_slot()`, `level()`, `save_profile()`, `load_profile()`.
- **Bağlantılar:** `MatchController`, `Arena`, `MainMenu`, `Hud`, `Bot`, `smoke_test.gd`, `asset_test.gd`.
- **Hafıza & Tuzaklar:** `sensitivity` ve `volume` özellikleri geriye uyumluluk için `Settings` üzerine yönlendirilen getter/setter'lardır. `GUN_GAME_LADDER` 11 silahın tamamını içerir. Testlerde `Game.save_enabled = false` olmalıdır.

### `scripts/core/sfx.gd`
- **Ne işe yarar:** `Sfx` autoload ses motoru. 66 adet `.ogg` ses dosyasını önbelleğe alır, ek olarak 8 adet prosedürel CS2/UI `AudioStreamWAV` sesi (`cs2_headshot_dink`, `cs2_headshot_kill`, `cs2_body_hit`, `cs2_kill_confirm`, `ui_click`, `ui_hover`, `streak_ready`, `nuke_alarm`) üretir. `Master` üzerinde AudioEffectHardLimiter, `World` veri yolunda `AudioEffectReverb` ve `UI` veri yolu kurar; 32 adet 3D ve 14 adet 2D havuzlanmış ses kanalı yönetir.
- **Sınıf / Ana Bileşenler:** `NAMES: Array[String]` (66 ses), `play()`, `play_at()`, `play_hit_confirm()`, `shot()` (susturuculu/uzak ses ayrımı), `stop_all()`, `_exit_tree()`.
- **Bağlantılar:** `Player`, `Combatant`, `Grenade`, `Effects`, `MatchController`, `MainMenu`, `Settings`, `asset_test.gd`.
- **Hafıza & Tuzaklar:** `stop_all()` hem `voice.stop()` hem `voice.stream = null` yapar ve `_exit_tree()` `_streams`'i temizler; aksi hâlde Godot çıkarken Ogg playback/resource sızıntı uyarısı verir. Yeni silah eklendiğinde `shot_<id>_0`, `_1`, `_far` dosyaları `NAMES` dizisine eklenmelidir.

---

## 3. Maç Akışı (`scripts/match/`)

### `scripts/match/match_controller.gd`
- **Ne işe yarar:** Tek bir maçın yaşam döngüsünü yöneten sahne kökü (`class_name MatchController extends Node3D`). Sayaç (`COUNTDOWN -> LIVE -> OVER`), oyuncu ve en fazla 19 bot oluşturma, en güvenli doğuş noktasını seçme, Conquest A/B/C ele geçirme, Gun Game merdiveni, asist/payback/savior/longshot/multikill puanlaması, yerden silah düşürme havuzu (`MAX_DROPPED_WEAPONS = 12`), 6 aşamalı killstreak sistemi (`4 UAV`, `5 Counter-UAV`, `6 Haste`, `8 Airstrike`, `10 Super Soldier`, `25 Tactical Nuke`) ve maç sonu profil kaydı.
- **Sınıf / Ana Bileşenler:** `signal player_killed`, `kill_logged`, `event_logged`, `reward`, `nuke_started`, `finished`; `spawn_dropped_weapon()`, `use_killstreak()`, `_tick_strikes()`, `_exit_tree()`.
- **Bağlantılar:** `scenes/match.tscn`, `Arena`, `Effects`, `Hud`, `Combatant`, `Player`, `Bot`, `DroppedWeapon`, `Grenade`.
- **Hafıza & Tuzaklar:** Hava saldırıları (`_airstrike`) `await get_tree().create_timer()` yerine `_pending_strikes` ile `_physics_process` içinde işlenir; böylece sahne yok edildiğinde sarkan coroutine/timer kalmaz. `_exit_tree()` tüm sözlük ve aktör dizilerini sıfırlar.

---

## 4. Aktörler, Animasyon, IK, Ragdoll ve Mühimmat (`scripts/actors/`)

### `scripts/actors/combatant.gd`
- **Ne işe yarar:** `Player` ve `Bot` için ortak savaş taban sınıfı (`class_name Combatant extends CharacterBody3D`). Can, Hardcore (60 HP) / Super Soldier (200 HP) ölçeği, silah envanteri, atış hızı/yayılma/spray bloom hesabı, FMJ ince duvar delme (`0.65 m`), yakın dövüş bıçağı (`try_melee`), el bombası atma (`try_grenade`), vuruş bölgesi (`head/chest/stomach/limb`), hedef arkası duvar kan sıçratması, mermi yavaşlatma (tagging), aktif kanama ve yenilenme başladığında kanamanın durması (`is_bleeding()`, `is_regenerating()`, `bleed_changed`), dinamik harita düşüş sınırı (`arena.map_bounds`), yerdeki silahla değişim (`equip_dropped_weapon`).
- **Sınıf / Ana Bileşenler:** `signal ammo_changed`, `health_changed`, `weapon_changed`, `reload_started`, `shot_fired`, `was_hit`, `landed_hit`, `damage_dealt`, `bleed_changed`, `died`.
- **Bağlantılar:** `Player`, `Bot`, `MatchController`, `Effects`, `WeaponState`, `DroppedWeapon`, `Grenade`.
- **Hafıza & Tuzaklar:** `WORLD_MASK = 1`, `SHOT_MASK = 1 | 2`. `_exit_tree()` içindeki `damage_log.clear()` ve `last_damage_at.clear()` çağrıları maç sonu temizliğinde döngüsel referans bırakmaz.

### `scripts/actors/player.gd`
- **Ne işe yarar:** Birinci şahıs oyuncu kontrolcüsü (`class_name Player extends Combatant`). Viewmodel doğrudan ana `$Head/Camera` altında tutulur ve GPU projeksiyonu her kare `view_model.set_fov_override(_vm_fov)` ile güncellenir (dünya FOV `60°..120°`, viewmodel `use_fov_override` `Settings.viewmodel_fov` -> `effective_aim_fov * ads_fov_scale` + `z_clip_scale=0.35`, solgunluk/SubViewport kaybı olmadan tam ana kamera tonemapping & gölge kalitesi), `_process()` içinde ekran yenileme hızıyla senkronize viewmodel güncellemesi, fare/dokunmatik bakış, depar (`SPRINT_SPEED`), kayma (`_start_slide`), kayma-zıplama momentumu, CS2 aim punch ve follow-recoil kamera geri tepmesi (`current_recoil_offset()`), silah bırakma/yerden alma taraması (`_scan_pickup()` katman `16`), dürbün açıldığında `ViewModel`'i gizleme.
- **Sınıf / Ana Bileşenler:** `view_model`, `camera`, `head`, `nearby_pickup`, `_vm_fov`, `look()`, `shake()`, `current_recoil_offset()`, `is_scoped()`.
- **Bağlantılar:** `scenes/player.tscn`, `ViewModel`, `TouchControls`, `Hud`, `HudOverlay`, `Settings`.
- **Hafıza & Tuzaklar:** Dünya FOV `120°` bile olsa viewmodel `use_fov_override` (`75°` varsayılan) ile `old1st` tutuş oranlarını ve tam dünya ışığını korur. Kayma hızı ve zıplama momentumu `SLIDE_SPEED = 10.5` ve `SLIDE_JUMP_SPEED = 8.8` ile `smoke_test.gd` tarafından doğrulanır.

### `scripts/actors/bot.gd`
- **Ne işe yarar:** `NavigationAgent3D` güdümlü yapay zekâ botu (`class_name Bot extends Combatant`). 4 zorluk seviyesi (`Easy..Pro` tepki süresi, nişan hatası, dönüş hızı), 150 derece görüş konisi + yakın ses algılama, Conquest hedef önceliği, strafe/sıkışma zıplaması, mesafeye bağlı bomba kullanımı ve ölümde `SoldierRig` fiziksel ragdoll tetikleme.
- **Sınıf / Ana Bileşenler:** `SKILL: Array[Vector3]`, `rig: SoldierRig`, `agent: NavigationAgent3D`.
- **Bağlantılar:** `scenes/bot.tscn`, `MatchController`, `Arena`, `SoldierRig`.
- **Hafıza & Tuzaklar:** `hit_zone_for_point()` için doğrudan `rig`'e güvenir.

### `scripts/actors/soldier_rig.gd`
- **Ne işe yarar:** Üçüncü şahıs asker görseli, hareket animasyonları (`Idle`, `Jog_Fwd`, `Sprint`, `Crouch_Idle`, `Crouch_Fwd`, `Jump`, `Death01`), silah tutma/geri tepme/yeniden doldurma pozu ve 13 kemikli CS2 tarzı `PhysicalBoneSimulator3D` ragdoll sistemi + `_RagdollScaleFix` (`SkeletonModifier3D`).
- **Sınıf / Ana Bileşenler:** `SOLDIER`, `ANIMATIONS`, `_RagdollScaleFix`, `_setup_ragdoll()`, `hit_zone_for_point()`, `die()`, `_apply_ragdoll_impulse()`, `_spawn_ragdoll_blood_pool()`, `_exit_tree()`.
- **Bağlantılar:** `Bot`, `ArmIK`, `WeaponModel`, `Effects`, `Settings.ragdoll_enabled`.
- **Hafıza & Tuzaklar:** `Armature_100` (`0.01` düğüm ölçeği) nedeniyle `PhysicalBoneSimulator3D`'nin global kemik pozlarına yazdığı `100.0` ölçek çarpanı hemen ardından çalışan `_RagdollScaleFix` tarafından ortonormalize edilip alt kemiklere (`Hand`, `Foot`, parmaklar) yayılır. `PhysicalBone3D`'de `.sleeping` olmadığı için `PhysicsServer3D.body_set_state(pb.get_rid(), BODY_STATE_SLEEPING, ...)` kullanılır. `_exit_tree()` ve `reset()` aktif ragdoll simülasyonu ile `_scale_fix`'i kapatır. Ölümde silah `controller.spawn_dropped_weapon()` ile sahneye düşer.

### `scripts/actors/view_model.gd`
- **Ne işe yarar:** Birinci şahıs kol ve silah animasyon motoru (`class_name ViewModel extends Node3D`). Orijinal `old1st` tutuş sabitleriyle (`HIP = Vector3(0.085, -0.19, -0.19)`, `HIP_PISTOL = Vector3(0.08, -0.165, -0.36)`), damped spring geri tepme, salınım (sway), adım sallanması (ADS'de %80 azaltılmış bob), `sight_point` merkezli ADS pivotu, bıçak/el bombası el animasyonları (`_offhand_pose`), tüfek şarjörü / pompalı fişek / altıpatlar silindir doldurma sekansları ve kullanıcı viewmodel ofsetiyle senkron omuz kök düzeltmesi.
- **Sınıf / Ana Bileşenler:** `gun: WeaponModel`, `aim_blend`, `set_weapon()`, `set_fov_override()`, `fire()`, `reload()`, `melee()`, `throw_grenade()`, `update()`.
- **Bağlantılar:** `Player`, `ArmIK`, `WeaponModel`, `Settings`, `asset_test.gd`.
- **Hafıza & Tuzaklar:** Her karede tüm `arms_rest` kemiklerinin konumu, dönüşü ve ölçeği (`set_bone_pose_scale(index, Vector3.ONE)`) sıfırlanır; kol materyalleri `_arms_materials` içinde `albedo = Color(0.8, 0.75, 0.72)`, `metallic = 0.45`, `roughness = 0.78`, `normal_scale = 1.45` tutularak `old1st` ön kol damar/ten kontrastı korunur. Tüm 11 silaha `< 0.5 mm` nişangâh hizası verir.

### `scripts/actors/arm_ik.gd`
- **Ne işe yarar:** Mixamo uyumlu iskeletler için 2 kemikli ters kinematik (`SkeletonModifier3D`) ve omurga eğme modülü (`class_name ArmIK`). Gövdeyi eğim/geri tepme yönüne büker, `place_gun` geri çağrısından sonra sağ/sol omuz-dirsek-bilek zincirlerini çözer ve `grip_pose` / `support_pose` / `magazine_pose` yardımcıları sağlar.
- **Bağlantılar:** `ViewModel`, `SoldierRig`, `hand_motion.res`, `asset_test.gd`.
- **Hafıza & Tuzaklar:** `HANDS` sabiti `assets/characters/hand_motion.res` dosyasını ön-yükler; kemik adları Mixamo standardına (`Spine`, `Spine1`, `Spine2`, `Left/RightArm`, `ForeArm`, `Hand`) bağlıdır.

### `scripts/actors/hand_motion.gd`
- **Ne işe yarar:** `assets/characters/hand_motion.res` kaynağının veri şemasını tanımlayan `Resource` sınıfı (`class_name HandMotion`). M4 animasyon paketinden pişirilmiş dinlenme pozu, tabanca sol el tutuşu, şarjör değiştirme kareleri (`clips`) ve 1P->3P bilek düzeltme matrislerini saklar.
- **Bağlantılar:** `ArmIK`, `ViewModel`, `SoldierRig`, `hand_motion.res`.

### `scripts/actors/grenade.gd`
- **Ne işe yarar:** Fiziksel el bombası aktörü ve genel patlama çözücüsü (`class_name Grenade extends RigidBody3D`). Seker, `2.6 s` sonra patlar; `Grenade.explode()` duvar ışın engelleme kontrolü (occlusion), kamera sarsıntısı, ragdoll patlama itkisi ve `Effects.explosion()` çağrısını yürütür. Hem el bombası hem Airstrike tarafından kullanılır.
- **Bağlantılar:** `Combatant`, `MatchController`, `Effects`, `Player`, `assets/weapons/grenade.glb`.

---

## 5. Silah Sistemi, Eklentiler ve Yerden Alma (`scripts/weapons/`)

### `scripts/weapons/weapon_data.gd`
- **Ne işe yarar:** Tek bir silahın tüm statik istatistiklerini ve 3D tutma noktalarını tanımlayan `Resource` sınıfı (`class_name WeaponData`). Atış modu, hasar, kafadan vuruş çarpanı, saçma sayısı, RPM, şarjör/yedek mermi, yayılma, geri tepme, menzil, ADS FOV, ağırlık hızı, dürbün durumu, `grip/support/magazine_point/ejector/sight_height/sight_side/muzzle`, `model_scale`, `aim_pitch_deg`, `reload_style` (`MAGAZINE/SHELLS/CYLINDER`), `bolt_travel`, `pump_action`.
- **Bağlantılar:** `data/weapons/*.tres`, `Game`, `WeaponState`, `WeaponModel`.

### `scripts/weapons/attachment_data.gd`
- **Ne işe yarar:** Modüler silah eklenti kataloğu ve istatistik hesaplayıcısı (`class_name AttachmentData`).
  - **Optikler:** `iron`, `coyote` (RDS), `holo`, `acog` (2.5x).
  - **Namlular:** `barrel_none`, `suppressor` (radar gizler, sesi bastırır), `muzzle_brake` (geri tepmeyi azaltır).
  - **Raylar:** `rail_none`, `laser_green`, `laser_red` (gerçek zamanlı ışın nişanı + hipfire bonusu).
  - **Kamuflajlar:** `camo_default`, `camo_slate`, `camo_desert`, `camo_stealth`, `camo_emerald`, `camo_crimson`.
- **Bağlantılar:** `WeaponState`, `WeaponModel`, `Game`, `MainMenu`, `MatchController`.

### `scripts/weapons/weapon_state.gd`
- **Ne işe yarar:** Taşınan bir silahın çalışma zamanı durumu (`class_name WeaponState extends RefCounted`). Mermi/yedek sayacı, tetik soğuması, yeniden doldurma süresi, Extended Mag (`%35` kapasite artışı) ve eklenti çarpanlarını (`effective_damage()`, `effective_recoil()`, `effective_aim_fov()`, `is_suppressed()`, vb.) yönetir.
- **Bağlantılar:** `Combatant`, `Player`, `Bot`, `AttachmentData`, `smoke_test.gd`.

### `scripts/weapons/weapon_model.gd`
- **Ne işe yarar:** Silah 3D model sarmalayıcısı (`class_name WeaponModel extends Node3D`). `model_scale` ölçeği uygular, `Mag` ve `Bolt` alt düğümlerini bağlar, üst ray (`OpticSocket`), `BarrelSocket` ve `RailSocket` kurar; gövde rayına Picatinny yükseltici (`riser`) ile tam oturan açık pencereli (hollow) red-dot/holo/ACOG gövdeleri, iron-sight ön arpacık tritium noktası (`_build_iron_pip`), susturucu/namlu freni/kamuflaj boyası uygular; raycast ile lazer ışını ve dünya katmanı duvar noktası (`LaserDot`) çizer; `prepare_first_person()` ve `set_fov_override()` ile 1P kol/silahları ana kamera (`layers = 1`) üzerinde `use_z_clip_scale` (`0.35`) + `use_fov_override` + `metallic = 0.45` ve anizotropik mipmap keskinliğiyle sunar.
- **Bağlantılar:** `ViewModel`, `SoldierRig`, `DroppedWeapon`, `AttachmentData`, `asset_test.gd`.

### `scripts/weapons/dropped_weapon.gd`
- **Ne işe yarar:** Ölen savaşçıların veya silah değiştiren oyuncunun yere düşürdüğü etkileşimli silah (`class_name DroppedWeapon extends RigidBody3D`). Katman `16` (`pickups`) üzerinde çarpışır, nabızlı yeşil yer halkası çizer ve `25.0 s` sonra kendini temizler.
- **Bağlantılar:** `MatchController`, `SoldierRig`, `Player`, `Combatant`, `WeaponModel`, `Hud`.

---

## 6. Dünya, Efektler ve CS:Source `.bsp`/`.vtf` Yükleyici (`scripts/world/`)

### `scripts/world/arena.gd`
- **Ne işe yarar:** Harita oluşturucu ve çevre yöneticisi (`class_name Arena extends NavigationRegion3D`). Varsayılan **Depot** (`60x60 m` simetrik arena, `old1st` uyumlu sıcak `floor` zemin ve `concrete` çevre duvarları, konteynerler, sandıklar, variller, yakıt bidonları, mühimmat kutuları, rampalar, binalar, A/B/C Conquest noktaları) haritasını kurar **veya** `Game.map_id != "depot"` ise `BspLoader.load_into()` ile `.bsp` haritasını yükler (hata olursa Depot'a düşer). Gökyüzü, sis ve `old1st` net temas gölgeleriyle (`shadow_bias=0.03`, `shadow_normal_bias=0.9`, `shadow_blur=1.0`, mobil `2048px`) güneş ışığını `Settings` değişikliklerine göre anlık günceller ve `NavigationMesh` pişirir.
- **Sınıf / Ana Bileşenler:** `spawns`, `footprints`, `conquest_points`, `map_bounds`, `bsp_info`, `random_point()`, `_bake_navigation()`, `_exit_tree()`.
- **Bağlantılar:** `MatchController`, `BspLoader`, `Minimap`, `Bot`, `Combatant`, `Settings`, `assets/textures/*`, `assets/props/*`.

### `scripts/world/bsp_loader.gd`
- **Ne işe yarar:** Counter-Strike: Source Valve Source Engine **VBSP v19 / v20 / v21** harita yükleyici (`class_name BspLoader extends RefCounted`). Dünya geometrisi (`LUMP_MODELS/FACES/EDGES/SURFEDGES/VERTEXES/PLANES`), fırça varlıkları (`func_detail`, vb.), `power 2..4` engebe yüzeyleri (`LUMP_DISPINFO` / `LUMP_DISP_VERTS`), gömülü `LUMP_PAKFILE` ZIP arşivi içinden `.vmt`/`.vtf` materyal çıkarımı + Poly Haven PBR yedek kaplama ve yansıtıcılık renklendirmesi, malzeme tipine göre `ConcavePolygonShape3D` çarpıştırıcıları, `info_player_counterterrorist` / `info_player_terrorist` doğuşları, `func_bomb_target` / `func_hostage_rescue` Conquest hedefleri, `light_environment` güneşi ve minimap duvar izleri üretir.
- **Bağlantılar:** `Arena`, `VtfLoader`, `Effects`, `assets/maps/css_killhouse.bsp`, `smoke_test.gd`.
- **Hafıza & Tuzaklar:** Godot 4 `PRIMITIVE_TRIANGLES` ön yüzleri saat yönünde sarım bekler (`(p1 - p0).cross(p2 - p0).dot(normal) < 0.0`); `bsp_loader.gd` bu sarımı otomatik zorlar. İnce `toolsclip` duvarlar görünmez çarpıştırıcı olarak eklenir.

### `scripts/world/vtf_loader.gd`
- **Ne işe yarar:** Valve Texture Format (`.vtf` v7.x) ikili doku çözücüsü (`class_name VtfLoader extends RefCounted`). `DXT1`, `DXT3`, `DXT5`, `RGBA8888`, `ABGR8888`, `RGB888`, `BGR888`, `BGRA8888` ve `BGRX8888` formatlarını doğrudan `ImageTexture`'a çevirir ve sıkıştırılmamış dokularda mipmap üretir.
- **Bağlantılar:** `BspLoader`.

### `scripts/world/effects.gd`
- **Ne işe yarar:** 240 FPS hedefi için sıfır-tahsisatlı havuzlanmış savaş efektleri (`class_name Effects extends Node3D`).
  - Havuzlar: `48` mermi izi (`tracer`), `96` mermi deliği (`_holes`), `64` duvar kan sıçraması (`_blood_decals`), `64` zemin kan damlası (`_blood_drops`), `32` kovan fırlatma (`_casings`), `4` patlama grubu (ateş, duman, enkaz, `OmniLight3D`), `14`'lü parçacık havuzları (`dust`, `chips`, `sparks`, `headshot_sparks`, `splinters`, `blood`, `blood_gush`, `blood_drip`, `mist`).
- **Sınıf / Ana Bileşenler:** `enum Surface { CONCRETE, METAL, WOOD }`, `impact()`, `blood()`, `blood_bleed_drip()`, `blood_splatter()`, `blood_pool()`, `headshot_spark()`, `tracer()`, `eject_casing()`, `explosion()`, `nuke_flash()`.
- **Bağlantılar:** `MatchController`, `Combatant`, `Player`, `SoldierRig`, `Grenade`.

---

## 7. Arayüz ve Dokunmatik Kontroller (`scripts/ui/`)

### `scripts/ui/ui_theme.gd`
- **Ne işe yarar:** Koyu taktik slate renk paleti (`PAPER #0F1216`, `BAND #161B22`, `EMERALD #2EE59D`, `BLUE #58A6FF`, `RED #FF4747`, `AMBER #FFB43B`), yeniden kullanılabilir `Control` kurucuları (`panel_box`, `button`, `label`, `badge`) ve ortak CS2 dinamik/statik/T-stili nişangâh çizicisi (`draw_cs2_crosshair()`).
- **Bağlantılar:** `MainMenu`, `SettingsMenu`, `CrosshairPreview`, `Hud`, `HudOverlay`, `Minimap`.

### `scripts/ui/main_menu.gd`
- **Ne işe yarar:** Ana menü ekranı (`scenes/main_menu.tscn` betiği). Üst bilgi şeridinde seviye/XP/K-D/galibiyet istatistikleri, `PLAY` (oyun modu, Harita / `.bsp` seçici + yenileme, bot sayısı, zorluk, Hardcore anahtarı, perk seçimi), `LOADOUT` (Birincil/İkincil silah, 4 eklenti yuvası + canlı 5'li istatistik çubuğu), `SETTINGS` (`SettingsMenu`) ve `CREDITS` iletişim penceresini kurar.
- **Bağlantılar:** `Game`, `Settings`, `SettingsMenu`, `AttachmentData`, `Credits`, `UiTheme`, `Sfx`.
- **Hafıza & Tuzaklar:** Başlangıç odaklanması sahne ağacına yerleştikten sonra `play.grab_focus.call_deferred()` ile çağrılır.

### `scripts/ui/settings_menu.gd`
- **Ne işe yarar:** 6 sekmeli tam ayar arayüzü (`class_name SettingsMenu extends PanelContainer`): `CROSSHAIR` (canlı `CrosshairPreview` + önayarlar), `CAMERA` (FOV, Viewmodel FOV & X/Y/Z/Bob), `GRAPHICS` (Low..240 FPS Comp önayarları + ayrıntılı anahtarlar), `AUDIO`, `CONTROLS`, `HUD`. Hem ana menüde hem maç içi duraklatma menüsünde gömülü kullanılır.
- **Sınıf / Ana Bileşenler:** `signal closed`, `set_show_close()`.
- **Bağlantılar:** `Settings`, `CrosshairPreview`, `MainMenu`, `Hud`, `UiTheme`.

### `scripts/ui/crosshair_preview.gd`
- **Ne işe yarar:** Ayarlar içindeki canlı etkileşimli CS2 nişangâh önizleme tuvali (`class_name CrosshairPreview extends Control`). Sol tıklamayla 4 farklı arka plan arasında döner ve açıkken simüle edilmiş ateş/follow-recoil tepmesini gösterir.
- **Bağlantılar:** `SettingsMenu`, `UiTheme`, `Settings`.

### `scripts/ui/hud.gd`
- **Ne işe yarar:** Bullet Force `gd.html` 8 bölgeli maç içi HUD yöneticisi (`class_name Hud extends CanvasLayer`).
  - Bölgeler: Sol üst dairesel radar (`Minimap`), üst orta skor kapsülü + hedef göstergesi + nükleer alarm bandı, sağ üst FPS rozeti + havuzlanmış killfeed (`FEED_SLOTS=5`), sağ kenar havuzlanmış bonus/ödül kartları, sol alt dinamik can/aktif kanama uyarısı/mermi/silah bilgisi, sağ alt 3'lü killstreak yuvası + telemetri kartı, orta `[E]` yerden silah alma istemi, TAB skor tablosu, ESC duraklatma ve gömülü `SettingsMenu`.
- **Bağlantılar:** `MatchController`, `Player`, `HudOverlay`, `Minimap`, `TouchControls`, `SettingsMenu`, `UiTheme`.
- **Hafıza & Tuzaklar:** `_exit_tree()` içinde `Settings.applied` sinyali mutlaka çözülür. Killfeed/bonus/event satırları node üretip silmek yerine ön-ayrılmış sabit slotları günceller (240 FPS sıfır GC yükü).

### `scripts/ui/hud_overlay.gd`
- **Ne işe yarar:** Tam ekran nişangâh ve geri bildirim katmanı (`class_name HudOverlay extends Control`). CS2 nişangâhı (`UiTheme.draw_cs2_crosshair`), keskin nişancı dürbün artısı (`_draw_scope`), vuruş çarpısı (`show_hitmarker`), dünya-ekran projeksiyonlu yüzen hasar sayıları (`show_damage_number`), aktif yaralıyken ekran kenarında akan kan damlaları (can yenileme başlayınca yeşil iyileşme parlamasıyla hızla kurur), yönlü hasar yayı ve taktik nükleer flaş çizer.
- **Bağlantılar:** `Hud`, `Player`, `UiTheme`, `Settings`.

### `scripts/ui/minimap.gd`
- **Ne işe yarar:** Dairesel Bullet Force radarı (`class_name Minimap extends Control`). Menzil halkaları, `N/E/S/W` dönen pusula çerçevesi, oyuncu FOV konisi, harita duvar izleri (`arena.footprints`), Conquest noktaları, susturucu + `Undetectable` perk filtreli düşman işaretleri, UAV taraması ve Counter-UAV aktifken parazitli kırmızı `NO SIGNAL` ekranı.
- **Bağlantılar:** `Hud`, `MatchController`, `Arena`, `Settings`, `UiTheme`.

### `scripts/ui/touch_controls.gd`
- **Ne işe yarar:** Android çoklu dokunma arayüzü (`class_name TouchControls extends Control`). Sol tarafta yüzer analog çubuk (üst ucu otomatik sprint), sağ tarafta sürükleyerek bakma (`FIRE` tuşunu kaydırırken de döner), `Settings.touch_button_scale` / `touch_opacity` uyumlu 12 eylem tuşu (`fire`, `aim`, `jump`, `crouch`, `reload`, `switch_weapon`, `grenade`, `melee`, `killstreak`, `pickup`, `pause`, `scoreboard`).
- **Bağlantılar:** `Hud`, `Player`, `Settings`.
- **Hafıza & Tuzaklar:** Oyuncu öldüğünde veya şarjör değiştirmeye başladığında (`player.weapon().is_reloading()`) kilitli `_aim_locked` durumunu otomatik bırakarak reload-ADS kilitlenme hatasını önler. `pickup` düğmesi yalnızca yakında `DroppedWeapon` varken çizilir.

### `scripts/ui/credits.gd`
- **Ne işe yarar:** Ana menü `CREDITS` penceresinde gösterilen CC BY 4.0 / CC0 / MIT telif listesi (`class_name Credits extends RefCounted`). Sketchfab silah/karakter/prop yazarları, Quaternius, Poly Haven, OpenGameArt ve Godot Engine lisans metinlerini döner.
- **Bağlantılar:** `MainMenu`, `assets/licenses/CREDITS.md`.

---

## 8. Sahneler (`scenes/`)

### `scenes/main_menu.tscn`
- **Ne işe yarar:** Uygulamanın giriş sahnesi (`project.godot` -> `run/main_scene`). Tek bir tam ekran `Control` düğümü üzerinde `scripts/ui/main_menu.gd` çalıştırır.

### `scenes/match.tscn`
- **Ne işe yarar:** Oyun maç sahnesi. Kök `Match` (`match_controller.gd`) altında `Arena` (`NavigationRegion3D` + `arena.gd`), `Actors` (`Node3D`), `Effects` (`Node3D` + `effects.gd`) ve `HUD` (`CanvasLayer` + `hud.gd`) hiyerarşisini kurar.

### `scenes/player.tscn`
- **Ne işe yarar:** Birinci şahıs oyuncu ön-yapımı (`CharacterBody3D` + `player.gd`). Kapsül çarpıştırıcı (`r=0.35, h=1.8`), `Head` (`y=1.65`), `Camera3D` (`near=0.03, far=250.0`) ve `ViewModel` (`view_model.gd`) içerir.

### `scenes/bot.tscn`
- **Ne işe yarar:** Yapay zekâ asker ön-yapımı (`CharacterBody3D` + `bot.gd`). Kapsül çarpıştırıcı (`r=0.35, h=1.8`), `NavigationAgent3D` ve `Rig` (`soldier_rig.gd`) içerir.

---

## 9. Silah Veri Kaynakları (`data/weapons/`)

Tüm dosyalar `WeaponData` (`scripts/weapons/weapon_data.gd`) tipinde `.tres` kaynaklarıdır ve `Game.WEAPONS` içinde kayıtlıdır:

1. **`data/weapons/ranger.tres`** — *Ranger AR* (`&"ranger"`, Birincil): Dengeli piyade tüfeği. 24 hasar, 700 RPM, 30/120 mermi, 2.1 s doldurma, `ranger.glb`.
2. **`data/weapons/lr300.tres`** — *LR-300 AR* (`&"lr300"`, Birincil): Yüksek tempolu hassas taarruz tüfeği (Sketchfab CC BY 4.0). 25 hasar (1.65x HS), 780 RPM, 30/120 mermi, 2.0 s doldurma, `lr300.glb`.
3. **`data/weapons/hammer.tres`** — *Hammer 762* (`&"hammer"`, Birincil): Ağır kalibreli taarruz tüfeği (AKM). 33 hasar, 580 RPM, 30/90 mermi, 2.4 s doldurma, `shot_sounds = 3`, `hammer.glb`.
4. **`data/weapons/scar_h.tres`** — *SCAR-H 762* (`&"scar_h"`, Birincil): Uzun menzilli ağır muharebe tüfeği (Sketchfab CC BY 4.0). 37 hasar (1.75x HS), 600 RPM, 20/100 mermi, 110 m menzil, `scar_h.glb`.
5. **`data/weapons/wasp.tres`** — *Wasp SMG* (`&"wasp"`, Birincil): Hızlı yakın mesafe hafif makineli (MP5A4). 19 hasar, 900 RPM, 32/160 mermi, +8% hareket hızı, `wasp.glb`.
6. **`data/weapons/scorpion.tres`** — *CX Scorpio* (`&"scorpion"`, Birincil): Ultra yüksek atış hızına sahip taktik SMG (Sketchfab CC BY 4.0). 21 hasar, 1050 RPM, 35/175 mermi, +9% hareket hızı, `scorpion.glb`.
7. **`data/weapons/breacher.tres`** — *Breacher 12* (`&"breacher"`, Birincil): Pompalı av tüfeği (`pump_action = true`, `reload_style = 1` tek tek fişek). 14x9 = 126 yakın hasar, 75 RPM, 7/35 mermi, `breacher.glb`.
8. **`data/weapons/longbow.tres`** — *Longbow SR* (`&"longbow"`, Birincil): Sürgülü keskin nişancı tüfeği (`has_scope = true`, `aim_fov = 18.0`, `sight_side = -0.0148`). 90 hasar (2.0x HS), 48 RPM, 5/30 mermi, 200 m menzil, `longbow.glb`.
9. **`data/weapons/bulwark.tres`** — *Bulwark LMG* (`&"bulwark"`, Birincil): Ağır makineli bastırma tüfeği (M60). 27 hasar, 640 RPM, 80/160 mermi, 4.6 s doldurma, `0.86x` hareket hızı, `bulwark.glb`.
10. **`data/weapons/sidekick.tres`** — *Sidekick 9* (`&"sidekick"`, İkincil `slot = 1`): Yarı otomatik tabanca (Beretta M9). 26 hasar, 420 RPM, 15/60 mermi, `reload_pistol`, `sidekick.glb`.
11. **`data/weapons/marshal.tres`** — *Marshal .44* (`&"marshal"`, İkincil `slot = 1`): Ağır altıpatlar (`reload_style = 2` silindir açılımı). 55 hasar (1.8x HS), 160 RPM, 6/36 mermi, `marshal.glb`.

---

## 10. Haritalar ve Varlıklar (`assets/`)

### `assets/maps/css_killhouse.bsp`
- **Ne işe yarar:** Proje ile birlikte gelen oynanabilir özgün Counter-Strike: Source **VBSP v20** haritası (~37 KB).
- **İçerik:** 134 fırça yüzeyi (`toolsskybox` hariç 122 çizilen yüzey), 1 adet `power 2` engebe tepesi (`LUMP_DISPINFO/DISP_VERTS`), 16 doğuş (`info_player_counterterrorist` / `info_player_terrorist`), 2 adet `func_bomb_target` (Conquest A/B), `light_environment` ve `LUMP_PAKFILE` ZIP içinde gömülü `materials/custom/tactical_logo.vmt` + `64x64 RGBA8888` VTF v7.2 dokusu.
- **Bağlantılar:** `Game.list_maps()`, `Arena`, `BspLoader`, `smoke_test.gd`, `export_presets.cfg`.

### `assets/licenses/CREDITS.md`
- **Ne işe yarar:** Proje dışından alınan tüm modeller, animasyonlar, PBR dokular ve seslerin yazar, lisans (CC BY 4.0 / CC0) ve kaynak URL kayıt defteri.

### Karakterler ve İskelet/Animasyon (`assets/characters/`)
- `arms.glb`: Birinci şahıs kol ağı ve Mixamo-uyumlu iskeleti (M4 paketi, CC BY 4.0).
- `arms_arms_color.png`, `arms_arms_normal.png`, `arms_arms_orm.png`: Birinci şahıs kol PBR dokuları (renk, normal, ORM).
- `hand_motion.res`: `HandMotion` ikili kaynağı; M4 şarjör doldurma/tutuş el pozları ve 1P->3P bilek düzeltme verisi.
- `soldier.glb`: Üçüncü şahıs SWAT asker modeli (Mateusz Woliński, CC BY 4.0; dikkat: ticari yayın öncesi parça lisans kontrolü önerilir).
- `soldier_anims.res`: Asker animasyon kütüphanesi (`Idle`, `Jog_Fwd`, `Sprint`, `Crouch_Idle`, `Crouch_Fwd`, `Jump`, `Death01` — Quaternius CC0 retarget).
- `soldier_soldier_color.png`, `soldier_soldier_normal.png`, `soldier_soldier_orm.png`: Üçüncü şahıs asker üniforma/teçhizat PBR dokuları (`Cloth` yüzeyi takım rengiyle boyanır).

### Silah Modelleri ve Dokuları (`assets/weapons/`)
- **Ranger AR (`ranger`):** `ranger.glb`, `ranger_ranger_albedo.png`, `ranger_ranger_albedo2.png`, `ranger_ranger_albedo3.png`, `ranger_ranger_normal.png`, `ranger_ranger_normal2.png`, `ranger_ranger_normal3.png`, `ranger_ranger_orm.png`, `ranger_ranger_orm2.png`, `ranger_ranger_orm3.png` (M4 modeli ve 3 materyal seti).
- **LR-300 AR (`lr300`):** `lr300.glb` (normalize edilmiş `-Z` namlu, `Gun`/`Mag`/`Bolt` düğümleri), `lr300_tex_0.png`, `lr300_tex_1.png`, `lr300_tex_2.png`, `lr300_tex_3.png`, `lr300_tex_4.png`, `lr300_tex_5.png` (6 harici PBR doku).
- **Hammer 762 (`hammer`):** `hammer.glb`, `hammer_hammer_albedo.png`, `hammer_hammer_albedo2.png`, `hammer_hammer_normal.png`, `hammer_hammer_normal2.png`, `hammer_hammer_orm.png`, `hammer_hammer_orm2.png`.
- **SCAR-H 762 (`scar_h`):** `scar_h.glb` (normalize edilmiş), `scar_h_tex_0.png`, `scar_h_tex_1.png`, `scar_h_tex_2.png`, `scar_h_tex_3.png`, `scar_h_tex_4.png`, `scar_h_tex_5.png` (6 harici PBR doku).
- **Wasp SMG (`wasp`):** `wasp.glb`, `wasp_wasp_albedo.png`, `wasp_wasp_albedo2.png`, `wasp_wasp_albedo3.png`, `wasp_wasp_normal.png`, `wasp_wasp_normal2.png`, `wasp_wasp_normal3.png`, `wasp_wasp_orm.png`, `wasp_wasp_orm2.png`, `wasp_wasp_orm3.png` (9 doku).
- **CX Scorpio (`scorpion`):** `scorpion.glb` (normalize edilmiş, `141 MB` -> `3.26 MB` küçültülmüş), `scorpion_tex_0.jpg`, `scorpion_tex_1.png`, `scorpion_tex_2.png`.
- **Breacher 12 (`breacher`):** `breacher.glb`, `breacher_breacher_albedo.png`, `breacher_breacher_albedo2.png`, `breacher_breacher_normal.png`, `breacher_breacher_normal2.png`, `breacher_breacher_orm.png`, `breacher_breacher_orm2.png`.
- **Longbow SR (`longbow`):** `longbow.glb`, `longbow_longbow_albedo.png`, `longbow_longbow_albedo2.png`, `longbow_longbow_normal.png`, `longbow_longbow_normal2.png`, `longbow_longbow_orm.png`, `longbow_longbow_orm2.png`.
- **Bulwark LMG (`bulwark`):** `bulwark.glb`, `bulwark_bulwark_albedo.png`, `bulwark_bulwark_albedo2.png`, `bulwark_bulwark_normal.png`, `bulwark_bulwark_normal2.png`, `bulwark_bulwark_orm.png`, `bulwark_bulwark_orm2.png`.
- **Sidekick 9 (`sidekick`):** `sidekick.glb`, `sidekick_sidekick_albedo.png`, `sidekick_sidekick_albedo2.png`, `sidekick_sidekick_normal.png`, `sidekick_sidekick_normal2.png`, `sidekick_sidekick_orm.png`, `sidekick_sidekick_orm2.png`.
- **Marshal .44 (`marshal`):** `marshal.glb`, `marshal_marshal_albedo.png`, `marshal_marshal_albedo2.png`, `marshal_marshal_normal.png`, `marshal_marshal_normal2.png`, `marshal_marshal_orm.png`, `marshal_marshal_orm2.png`.
- **El Bıçağı (`knife`):** `knife.glb`, `knife_knife_color.png`, `knife_knife_normal.png`, `knife_knife_orm.png` (`ViewModel` yakın dövüşünde kullanılır).
- **El Bombası (`grenade`):** `grenade.glb`, `grenade_grenade_color.png`, `grenade_grenade_normal.png`, `grenade_grenade_orm.png` (`ViewModel` ve `Grenade` tarafından kullanılır).

### Çevre Propları (`assets/props/`)
- **Konteyner:** `container.glb`, `container_container_color.png`, `container_container_normal.png`, `container_container_orm.png` (`Arena` tarafından kırmızı/mavi/yeşil/sarı tonlanır).
- **Ahşap Sandık:** `crate.glb`, `crate_crate_color.png`, `crate_crate_normal.png`, `crate_crate_orm.png`.
- **Varil:** `barrel.glb`, `barrel_barrel_color.png`, `barrel_barrel_normal.png`, `barrel_barrel_orm.png`.
- **Beton Bariyer (standart & sarı):** `barrier.glb`, `barrier_barrier_color.png`, `barrier_barrier_normal.png`, `barrier_barrier_orm.png`, `barrier_y.glb`, `barrier_y_barrier_y_color.png`, `barrier_y_barrier_y_normal.png`, `barrier_y_barrier_y_orm.png`.
- **Taktik Mühimmat Kutusu (Quaternius CC0):** `ammo_box.glb`, `ammo_box_Atlas.png`.
- **Yakıt Bidonu (Quaternius CC0):** `gas_can.glb` (dokular `.glb` içinde gömülü).

### Poly Haven 1K PBR Yüzey Dokuları (`assets/textures/`)
`Arena._material()` ve `BspLoader` yedek yüzey eşleyicisi tarafından kullanılır (her yüzey için `_color.jpg`, `_normal.jpg`, `_orm.jpg` üçlüsü, toplam 21 dosya):
- **Asfalt (Poly Haven `asphalt_02` — Depot zemini ve BSP asfalt/yol dokuları):** `asphalt_color.jpg`, `asphalt_normal.jpg`, `asphalt_orm.jpg`
- **Tuğla (Poly Haven `red_brick_03` — dış sınır duvarları ve BSP tuğla dokuları):** `brick_color.jpg`, `brick_normal.jpg`, `brick_orm.jpg`
- **Beton Duvar (`concrete_wall_008` — beton duvar ve bariyerler):** `concrete_color.jpg`, `concrete_normal.jpg`, `concrete_orm.jpg`
- **Zemin Betonu (`concrete_floor_worn_001` — beton/taş zeminler):** `floor_color.jpg`, `floor_normal.jpg`, `floor_orm.jpg`
- **Metal (`metal_plate` — rampalar ve metal yüzeyler):** `metal_color.jpg`, `metal_normal.jpg`, `metal_orm.jpg`
- **Sıva (`plastered_wall_04` — binalar ve iç sıva duvarları):** `plaster_color.jpg`, `plaster_normal.jpg`, `plaster_orm.jpg`
- **Çatı (`corrugated_iron_02` — bina çatıları):** `roof_color.jpg`, `roof_normal.jpg`, `roof_orm.jpg`

### Ses Efektleri (`assets/sounds/` — 66 adet `.ogg`)
`Sfx` autoload'u ve `tests/asset_test.gd` tarafından doğrulanır:
- **Silah atış sesleri (yakın + `_far` uzak mesafe):**
  - `shot_ranger_0.ogg`, `shot_ranger_1.ogg`, `shot_ranger_far.ogg`
  - `shot_lr300_0.ogg`, `shot_lr300_1.ogg`, `shot_lr300_far.ogg`
  - `shot_hammer_0.ogg`, `shot_hammer_1.ogg`, `shot_hammer_2.ogg`, `shot_hammer_far.ogg`
  - `shot_scar_h_0.ogg`, `shot_scar_h_1.ogg`, `shot_scar_h_2.ogg`, `shot_scar_h_far.ogg`
  - `shot_wasp_0.ogg`, `shot_wasp_1.ogg`, `shot_wasp_2.ogg`, `shot_wasp_far.ogg`
  - `shot_scorpion_0.ogg`, `shot_scorpion_1.ogg`, `shot_scorpion_far.ogg`
  - `shot_breacher_0.ogg`, `shot_breacher_1.ogg`, `shot_breacher_far.ogg`
  - `shot_longbow_0.ogg`, `shot_longbow_1.ogg`, `shot_longbow_far.ogg`
  - `shot_bulwark_0.ogg`, `shot_bulwark_1.ogg`, `shot_bulwark_2.ogg`, `shot_bulwark_far.ogg`
  - `shot_sidekick_0.ogg`, `shot_sidekick_1.ogg`, `shot_sidekick_2.ogg`, `shot_sidekick_far.ogg`
  - `shot_marshal_0.ogg`, `shot_marshal_1.ogg`, `shot_marshal_far.ogg`
- **Yüzey ve vücut vuruş sesleri:**
  - `hit_concrete_0.ogg`, `hit_concrete_1.ogg`, `hit_concrete_2.ogg`
  - `hit_metal_0.ogg`, `hit_metal_1.ogg`, `hit_metal_2.ogg`
  - `hit_wood_0.ogg`, `hit_wood_1.ogg`, `hit_wood_2.ogg`
  - `hit_flesh_0.ogg`, `hit_flesh_1.ogg`, `hit_flesh_2.ogg`
  - `hit_armour.ogg`, `hit_helmet.ogg` (CS2 zırh/kask çarpma sesi)
- **Şarjör, adım, yakın dövüş, patlama ve vuruş belirteci:**
  - `reload_rifle.ogg`, `reload_pistol.ogg`, `reload_shell.ogg`, `dry.ogg`
  - `step_0.ogg`, `step_1.ogg`, `step_2.ogg`
  - `knife_swing_0.ogg`, `knife_swing_1.ogg`, `knife_hit.ogg`, `explosion.ogg`
  - `marker.ogg`, `marker_head.ogg`, `marker_kill.ogg`

---

## 11. Otomatik Testler (`tests/`)

`export_presets.cfg` (`exclude_filter="tests/*"`) sayesinde APK'ya dahil edilmezler.

### `tests/asset_test.tscn` ve `tests/asset_test.gd`
- **Ne işe yarar:** 11 silahın 3. şahıs/1. şahıs el ve nişangâh hizalamasını (`< 3 cm` / `< 2 cm` ve `< 4 mm`), 13 kemikli CS2 ragdoll kuruluşunu ve iskelet kemiklerinin ölçek/dağılımını (`scale_err=0.0000`), `Depot` prop metre ölçeğini, 21 arena dokusu mipmap'ini, eklenti yuvaları/lazer/susturucu montajını, 66 ses dosyası + prosedürel CS2 sesini ve 4 ardışık maçta nesne sızıntısı olmadığını (`matches do not leak objects`) doğrulayan başsız test takımı.
- **Bağlantılar:** `SoldierRig`, `ViewModel`, `WeaponModel`, `MatchController`, `Sfx`, `Game`, `Settings`.
- **Hafıza & Tuzaklar:** `Game.save_enabled = false`, `Settings.save_enabled = false` kullanır. `Sfx.stop_all()` sonrası headless `AudioDriverDummy` oynatma temizliği için 60 ms beklenir.

### `tests/smoke_test.tscn` ve `tests/smoke_test.gd`
- **Ne işe yarar:** Uçtan uca mekanik doğrulama testi: ayar önayarları ve eklenti modifiye hesapları, `css_killhouse.bsp` VBSP v20 yükleme + engebe + gömülü VTF + NavMesh CT->T yolu + bot navigasyonu, maç geri sayımı/kayma/vücut ve kafa hasarı, aktif kanama + yenilenme başlayınca kanamanın durması, mermi/atış hızı/reload/silah değişimi/patlama/killstreak (UAV/Counter-UAV) ve 4 oyun modunun (`FFA`, `TDM`, `Conquest`, `Gun Game`) sıfırdan bitişe kadar botlarla çalışması.
- **Bağlantılar:** `MatchController`, `Arena`, `BspLoader`, `VtfLoader`, `Game`, `Settings`, `Grenade`.

---

## 12. Derleme Çıktıları (`build/`)

### `build/.gdignore`
- **Ne işe yarar:** Godot editörünün/import sisteminin `build/` klasörü içindeki `.apk` ve `.idsig` dosyalarını proje varlığı olarak taramasını engeller.

### `build/oldstrike-debug.apk`
- **Ne işe yarar:** Project Strike `0.1.0` için imzalı Android `arm64-v8a` debug kurulum paketi (`export_presets.cfg` hedefi).

### `build/oldstrike-debugv1.apk`
- **Ne işe yarar:** Güncellemelerden önceki orijinal `0.1.0` APK'nın 99 MB boyutundaki korunan ilk sürüm yedeği.
- **Hafıza & Tuzaklar:** Asla üzerine yazılmamalı veya silinmemelidir.

### `build/oldstrike-debug.apk.idsig`
- **Ne işe yarar:** Android `apksigner` / v4 APK imza yan dosyası (dışa aktarma sırasında üretilir).

---

## 13. İlk Sürüm Proje Arşivi (`old1st/`)

### `old1st/` (Tam Bağımsız İlk `0.1.0` Projesi)
- **Ne işe yarar:** `0.2.0` ve `gd.html` yenilemeleri başlamadan önceki **saf ilk `0.1.0` kaynak projesinin** (`before_ctt.tar`) eksiksiz kopyasıdır (8 silah: `ranger`, `hammer`, `wasp`, `breacher`, `longbow`, `bulwark`, `sidekick`, `marshal`; `Settings` autoload yok, yalnızca `Game` + `Sfx`; 51 `.ogg` ses; sade Depot haritası ve orijinal viewmodel/HUD).
- **Önemli dosyalar:**
  - `old1st/project.godot`, `old1st/export_presets.cfg`, `old1st/.gitignore`
  - `old1st/.gdignore`: Üst `strikeold/` Godot projesinin `old1st/` içindeki sınıfları (`Combatant`, `Player`, vb.) tarayıp çakışma çıkarmasını önler; `old1st/` doğrudan `--path .../old1st` ile açıldığında bağımsız proje olarak sorunsuz çalışır.
  - `old1st/.nomedia`: Android medya tarayıcısının varlıkları galeriye eklemesini engeller.
  - `old1st/scripts/` (`core/game.gd`, `core/sfx.gd`, `match/`, `actors/`, `weapons/`, `world/`, `ui/`), `old1st/scenes/`, `old1st/data/weapons/` (8 `.tres`), `old1st/assets/`, `old1st/tests/` (`asset_test.tscn`, `smoke_test.tscn`).
- **Hafıza & Tuzaklar:** `export_presets.cfg` içinde `exclude_filter="tests/*,old1st/*"` ile üst proje APK'sına girmesi de engellenmiştir. Karşılaştırma veya saf `0.1.0` derlemesi için salt okunur referans olarak kullan.
