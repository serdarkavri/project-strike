# OpenCode

OpenCode `AGENTS.md` dosyasını kendisi okur; ortak kurallar oradadır. Bu dosyanın da yüklenmesi için proje kökündeki `opencode.json` içine şunu ekle:

```json
{
  "$schema": "https://opencode.ai/config.json",
  "instructions": ["OPENCODE.md", "MEMORY.md", "ROADMAP.md"]
}
```

## OpenCode'a özel
- Kullanıcıya Türkçe yanıt ver.
- Bu eski sürümdür. Yeni özellikler `../strike_godot` içinde geliştirilir.
- `.glb`, `.png`, `.ogg` ve `.res` dosyalarını metin olarak açma.
