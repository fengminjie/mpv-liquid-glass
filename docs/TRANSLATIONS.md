# Translations & Localization

**mpv-liquid-glass** supports runtime bilingual switching (`zh` <-> `en`) and external JSON translation packs.

## Adding or Overriding a Language (`liquid_glass-locale.json`)

1. Open [src/script-opts/liquid_glass-locale.json](../src/script-opts/liquid_glass-locale.json).
2. Add a top-level object keyed by an ISO language tag (for example `"ja"`, `"fr"`, `"es"`), matching the keys in `default`.
   - Any omitted keys automatically fall back to English (`default` strings in [src/scripts/liquid_glass/data/locales.lua](../src/scripts/liquid_glass/data/locales.lua)).
   - `"default"` itself is reserved and cannot be overwritten in JSON.
3. Activate your locale in `script-opts/liquid_glass.conf`:

```ini
language=ja
```

## Runtime Toggle Behavior

Sending `script-message-to liquid_glass toggle-language` switches between `"zh"` and `"en"`, saves `language` into `~~/liquid-glass-prefs.json`, updates `user-data/liquid-glass/language`, and refreshes any open menus in place. The Sound Mode menu selects the plugin’s localized labels during the same refresh and preserves the active preset.
