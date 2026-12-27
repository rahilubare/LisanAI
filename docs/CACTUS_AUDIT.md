# Cactus SDK Compatibility Audit (December 2026)

Per project instructions, official Cactus Compute repositories, docs, Maven artifacts, and pub.dev packages were inspected before writing code.

## Findings

1. **Official Flutter package archived:**
   - Repo: `https://github.com/cactus-compute/cactus-flutter`
   - Status: **Archived by owner on July 24, 2026** (read-only).
   - pub.dev `cactus` 1.3.0 has not been updated since December 2025.

2. **Official Kotlin/Android package archived:**
   - Repo: `https://github.com/cactus-compute/cactus-kotlin`
   - Status: **Archived by owner on July 24, 2026** (read-only).
   - Last Maven Central artifact: `com.cactuscompute:cactus-android:1.4.3-beta` (February 2026).

3. **Critical model-loading incompatibility in `cactus-android:1.4.3-beta`:**
   - Issue: `https://github.com/cactus-compute/engine/issues/795` (opened August 21, 2026, open).
   - Currently published HuggingFace CACT quantized weights (`qwen3-0.6b-int4`, `lfm2.5-350m-int4`, `gemma-3-270m-it-int4/int8`, etc.) fail to initialize (`cactus_init` returns `0`/`null`) in `1.4.3-beta` due to a tensor header flag mismatch (`FLAG_INTERLEAVED = 1<<3` vs `FLAG_INTERLEAVED_4ROW = 1<<2`).
   - Additionally, the AAR's built-in Supabase model catalog key is shipped redacted.

4. **Third-party `cactus_dart` 1.14.0:**
   - Unverified uploader on pub.dev, 0 likes, 85 downloads, published June 2026, pins older Cactus 1.14.0 native binaries.

5. **Upstream Cactus v2.x–v4.x:**
   - Now ships primarily via source build (`cactus build --android` producing `libcactus_engine.so`) rather than a maintained Android Maven AAR or pub.dev plugin.

## Chosen Maintained Alternative (Phase 1)

- Package: **`llamadart` 0.37.0** (verified publisher `leehack.com`, MIT license, actively updated December 2026).
- Engine: **llama.cpp** native ARM64 Android runtime (downloaded automatically by Dart build hook; no manual C++ toolchain required).
- Privacy: Zero telemetry, zero API keys, zero cloud fallback, 100% offline inference after model download.
- Models: Standard verified **GGUF** files from official HuggingFace repositories (`Qwen`, `unsloth`) with pinned byte sizes and SHA-256 digests.

## Future Swap-In Path

The native Kotlin channel `dev.personalai/cactus_bridge` (`CactusBridgeChannel.kt`) is reserved. Once Cactus publishes a verified Android AAR (or prebuilt `libcactus_engine.so` matching current HF weights), a `CactusLocalAIService` implementation can plug directly into `LocalAIService`.
