## Summary

<!-- Briefly describe your changes and why they are needed. -->

## Checklist

- [ ] Respects Layer 0 -> Layer 4 module boundaries (`docs/ARCHITECTURE.md`)
- [ ] New user-facing strings use `core/i18n.lua` + `liquid_glass-locale.json`
- [ ] Companion script changes live under `extras/` and use public IPC / `user-data/*`
- [ ] Passed `python tools/verify_repo.py` and `python tools/build_release.py --dry-run`
- [ ] Passed `python tools/verify_install.py` (when touching `installers/` or packaging)
