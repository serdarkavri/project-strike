# ROADMAP — Project Strike 0.1.0 (CS:GO + CoD Hibrit FPS)

Her oturumda yalnızca **tek** madde seçilir; tamamlanan ve testten (`asset_test.tscn` + `smoke_test.tscn`) geçen maddeler `[x]` olarak işaretlenir.

## Faz 0 — 0.1.0 Çalışan Çekirdek (Doğrulandı)
- [x] Godot 4.8 çekirdek autoload sırası (`Settings -> Game -> Sfx`) ve 55 kalıcı CS2 ayarı (`user://settings.cfg`)
- [x] 11 silah (`data/weapons/*.tres`), modüler eklentiler (optik/namlu/lazer/kamuflaj) ve yerden silah alma (`DroppedWeapon`)
- [x] Ana kamera üzerinde shader-projeksiyonlu `ViewModel` (`use_fov_override`, `use_z_clip_scale=0.35`, `< 0.6 mm` nişangâh hizası) ve Mixamo `ArmIK`
- [x] 3. şahıs `SoldierRig`, 13 kemikli CS2 `PhysicalBoneSimulator3D` ragdoll (`_RagdollScaleFix`) ve aktif kanama/yenilenme
- [x] 4 oyun modu (FFA, TDM, Conquest, Gun Game), 10 perk, 6 aşamalı killstreak, 8 bölgeli havuzlanmış HUD ve 12 tuşlu `TouchControls`
- [x] CS:Source `.bsp` (VBSP v19/20/21) + `.vtf` yükleyici ve gömülü `assets/maps/css_killhouse.bsp`
- [x] Başsız otomatik testler (`tests/asset_test.tscn` ve `tests/smoke_test.tscn` — `RESULT: PASS`, 0 sızıntı)

## Faz 1 — Oturum Disiplini & Proje Hijyeni
- [ ] `CLAUDE.md`, `docs/STATE.md`, `docs/ROADMAP.md` ve `.claude/skills/fps-combat-architect/SKILL.md` yapısının depoya eklenmesi
- [ ] `project.godot` içindeki `config/name="Project Strike (4.8) (4.8)"` tekrarının `Project Strike` olarak düzeltilmesi
- [ ] `export_presets.cfg` içinde yan yana kurulum gerekiyorsa `package/unique_name` değerinin `org.strike.prototype.old` olarak ayrıştırılması

## Faz 2 — CS:GO + CoD Hibrit Combat İnce Ayarı
- [x] Mixamo Pro Rifle Pack kliplerinin soldier rig'ine aktarımı (`tools/build_anims.gd`), 8 yönlü hareket, yön/bölgeye göre ölüm klipleri
- [x] Siyah ve yeşil takım üniforması, oyuncu ve bot ölürken silahın elden düşmesi, ragdoll uzuv çarpışması
- [x] Ragdoll yeniden yazımı (Jolt, 15 gövde, kapalı eklemler) ve `asset_test` içinde çizim/eklem/zemin kontrolleri
- [x] Scorpion ve Marshal model düzeltmesi, silah bazlı gez/arpacık hizası, kumaş kollar, bıçak tutuşu, namlu dumanı, düz ölüm kamerası (cihaz denemesi bekliyor)
- [x] Source/CS2 ragdoll darbe ve momentum: hız devri, bölge/silah gücüne göre itki ve açısal dönme, mesafeli patlama itkisi, güvenli itki/dönme tavanları (2026-12-21)
- [ ] Hareket-isabet dengesi: CS:GO counter-strafe / hız bazlı yayılma cezası ile CoD kayma (`SLIDE_SPEED=10.5`) ve ADS geçişinin ince ayarı (`scripts/actors/combatant.gd`, `scripts/actors/player.gd`)
- [ ] Silah bazlı belirgin geri tepme (spray pattern) ve ilk mermi isabet eğrilerinin kalibrasyonu (`scripts/weapons/weapon_data.gd`, `scripts/weapons/weapon_state.gd`)
- [ ] Vuruş geri bildirimi, kask/zırh ses katmanları ve dokunmatik HUD/ADS ergonomi iyileştirmeleri (`scripts/ui/hud.gd`, `scripts/ui/touch_controls.gd`, `scripts/core/sfx.gd`)
- [ ] Her combat değişikliğinin `tests/smoke_test.gd` ve `tests/asset_test.gd` kapsamına eklenerek doğrulanması

## Faz 3 — Harita, Bot Taktikleri & Android Yayın Hazırlığı
- [ ] Bot siper/strafe kararları, yakın ses tepkisi ve `.bsp` harita navigasyon kararlılığı (`scripts/actors/bot.gd`, `scripts/world/bsp_loader.gd`)
- [ ] `assets/characters/soldier.glb` parça lisans doğrulaması ve `assets/licenses/CREDITS.md` / `scripts/ui/credits.gd` güncellemesi
- [ ] `build/oldstrike-debugv1.apk` yedeğini koruyarak temiz `build/oldstrike-debug.apk` dışa aktarma ve cihaz üzerinde FPS/dokunmatik doğrulaması
- [x] Hepsi ragdoll ölüm, kemik hitbox'ları, Gilla kan sıçraması, kask kopması, namlu ısınma/duman, kovan sesi ve düşüş, `Rifle Run.fbx` koşusu (2026-12-20)
- [x] Görünmeyen karakter/mermi izi (editör içe aktarma bağımlılığı) düzeltmesi, namlu soğuma dumanı, silah başına CC0 atış sesleri, CS2/Bullet Force HUD ve 3D lobi menüsü, mobil FPS ayarları (2026-12-21)
- [x] `.bsp` harita gri/bembeyaz düzeltmesi: ışık sınırı, harici VMT/VTF, genişletilmiş Poly Haven yedek eşleştirmesi (2026-12-21)
- [x] Atış hissiyatı: counter-strafe yayılma eğrisi, kontrollü geri tepme + recovery, ViewModel kickback/roll/vuruş hissi (2026-12-21)
- [x] Ayrıntılı kan: ıslak çok katmanlı duvar sıçraması + süzülen sızıntı, kafa jeti/sisi, 2.8 sn büyüyen kan havuzu, iz bırakan damlalar, HUD damla yoğunluğu ve akıcı kuruma (2026-12-20)
- [x] CS2 tarzı baloncuksuz kan: 4 varyasyonlu 256 px prosedürel sıçrama atlası (atardamar kolları, uydu damlalar, düzensiz havuz), vişne-> mat kahverengi-gri 10-15 sn kuruma, hıza hizalı şerit parçacıklar ve sprey sisi (2026-12-21)
