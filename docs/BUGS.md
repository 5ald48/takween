# Known bugs and limitations

No confirmed bugs are recorded yet.

## Limitations (from the README)
- Pure GDScript: the worst case (whole map in motion) is about 20 ms per tick, limited by the
  interpreter.
- UI text is English only (the default font has no Arabic glyphs).
- Web export is single-threaded; multithreading turns itself off.
- Performance numbers were measured on one CPU core in headless 4.5.1; threads were not measured.
