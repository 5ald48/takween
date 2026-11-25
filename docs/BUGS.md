# Known bugs and limitations

No confirmed bugs are recorded yet.

## Limitations
- Pure GDScript: the worst case (whole map in motion) is about 20 ms per tick, limited by the
  interpreter. Going further would need C++/Rust (GDExtension), compute shaders (not available
  in the Compatibility renderer) or a smaller map.
- UI text is English only (the default font has no Arabic glyphs). Arabic needs a font with
  those glyphs set in the theme.
- Web export is single-threaded; multithreading turns itself off.
- Performance numbers were measured on one CPU core in headless 4.5.1; threads were not measured.
- `addons/ziva_agent` is a third-party editor add-on and is not part of the game.
- `sand.gdshader` was left over from an earlier version; it is not in the project anymore.
