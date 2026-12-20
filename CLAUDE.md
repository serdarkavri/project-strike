# CLAUDE.md — CS:GO + Call of Duty Hibrit FPS (Godot 4.8 · Termux/Android)

@AGENTS.md @MEMORY.md

Bu dosya her oturum başında otomatik yüklenen sabit proje anayasasıdır. Ayrıntılı iş akışı, combat mekanikleri, dosya haritası ve şablonlar için `.claude/skills/fps-combat-architect/SKILL.md` (`/fps-combat-architect`) becerisini izle.

## 1. Zorunlu Oturum ve Hafıza Kuralları (Unutmayı Önleme)

1. **Başlangıçta oku:** Her yeni oturumda kod yazmadan önce `docs/STATE.md` ve `docs/ROADMAP.md` dosyalarını oku; ardından `git status -s` ve `git log -n 5 --oneline` çalıştır.
2. **Dar kapsamda kal:** Tüm projeyi gereksiz yere tarama; yalnızca `docs/STATE.md` içinde belirtilen aktif sahne ve script'leri aç. Dosya sorumlulukları için önce `FILE_MEMORY.md` belgesine bak.
3. **Tek görev disiplini:** Her oturumda yalnızca bir alt özellik veya tek bir hata üzerinde çalış.
4. **Devir (Handoff):** Çalışan her adımdan sonra veya kullanıcı ara vereceğini söylediğinde `docs/STATE.md` dosyasını **en fazla 50 satır** olacak şekilde güncelle, tamamlananları `docs/ROADMAP.md` içinde `[x]` işaretle ve tek satırlık bir `git commit` komutu öner.

## 2. Otomatik Model + Effort Başlığı (Kota Koruması)

Verdiğin her görev, plan veya sonraki adımın en üstüne şu satırı ekle:

`Model: <Model> | Effort: <Low / Medium / High> — <kısa gerekçe>`

## 3. Proje ve Termux/Android Sabit Kuralları

- **Dil:** Kullanıcıya Türkçe yanıt ver. Kodu, komutları, dosya yollarını, GDScript yorumlarını ve günlük çıktılarını olduğu gibi (İngilizce) bırak.
- **Sürüm izolasyonu:** Bu depo `Project Strike 0.1.0` (`serdarkavri/project-strike`) içindir. Kardeş `../strike_godot` (0.2.0) klasörüne ve salt-okunur `old1st/` arşivine dokunma, oradan dosya kopyalama. `build/oldstrike-debugv1.apk` yedeğini asla silme veya üzerine yazma.
- **Godot 4.8 GDScript kuralları:** Tüm değişken, parametre ve dönüş değerleri statik tipli olmalı; girinti `Tab` ile yapılmalı. Godot 3 sözdizimi (`yield`, `export var`, `KinematicBody`) kullanma.
- **Kırılmaz bağımlılıklar:** `project.godot` içindeki autoload sırasını (`Settings -> Game -> Sfx`) ve 3D fizik katmanlarını (`1=world, 2=actors, 3=projectiles, 4=ragdoll, 5=pickups`) değiştirme. `export_presets.cfg` içinde `include_filter="*.bsp"` satırını koru.
- **Güvenlik ve Git:** Ticari oyunlardan varlık veya kod alma; API tokeni veya `.keystore` dosyasını repoya koyma. Kullanıcı açıkça istemedikçe `git commit` veya `git push` çalıştırma.

## 4. Zorunlu Doğrulama Komutları (Termux / Headless)

Kod veya sahne değişikliği sonrası aşağıdaki komutların ikisi de `RESULT: PASS` (0 sızıntı) vermelidir (`Game.save_enabled = false` ve `Settings.save_enabled = false` korunur):

```bash
godot --headless --path . --import
godot --headless --path . --fixed-fps 60 res://tests/asset_test.tscn
godot --headless --path . --fixed-fps 60 res://tests/smoke_test.tscn
```
