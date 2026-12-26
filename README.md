# LumiRoll · 光卷暗房

**100% On-Device 35mm Analog Film Camera, Shake-to-Develop Instant Prints & 4-Cut Photo Booth for iOS 16+ (Bilingual `EN / 简体中文`)**

LumiRoll turns your iPhone into a tactile brushed-titanium 35mm film camera, physical shake-to-develop instant print darkroom, and Korean-style 4-cut photo booth — built in pure native **SwiftUI + CoreImage + AVFoundation + CoreMotion + AVAudioEngine** with **zero third-party dependencies**, **zero servers**, and **zero tracking**.

- **Bundle ID**: `com.cindy.LumiRoll`
- **Minimum OS**: `iOS 16.0+` (iPhone)
- **Privacy**: 100% On-Device (`Data Not Collected`, full `PrivacyInfo.xcprivacy`)

## Core Highlights

1. **8 Original GPU CoreImage Analog Film Emulsions**
   - `Solar 400` (Warm golden portrait skin & pastel highlights)
   - `Kyoto 400` (Crisp jade shadows & airy daylight)
   - `Neon 800T` (Tungsten night blues & **true crimson highlight Halation bloom**)
   - `Cyber 98 CCD` (Y2K cool cyan digicam nostalgia)
   - `Emerald 2046` (Hong Kong cinema emerald shadows & warm amber mist)
   - `Noir 400 B&W` (High-contrast silver gelatin monochrome)
   - `Instant 72` (Creamy dreamy fade & soft teal shadows)
   - `Sunset 27` (Punchy disposable 35mm flash & warm light leak)
2. **Tactile Analog Camera + Shake-to-Develop Instant Prints (`CoreMotion`)**
   - Real-time GPU-filtered `AVCaptureSession` viewfinder + built-in **Studio Demo Scenes** for instant indoor/Simulator preview.
   - Synthesized `AVAudioEngine` mechanical twin-curtain shutter, 35mm canister dial detents, and motorized instant film ejection sound.
   - **Physical Shake-to-Develop**: Instant print ejects in milky chemical fog and clears smoothly from `0% → 100%` as you physically shake your iPhone (or hold your thumb to warm the paper), complete with 6 collectible instant papers and handwritten captions.
3. **Darkroom Photo Lab & 6 Viral Share Frames**
   - Import any photo from your Photos library, press-and-hold for instant Before/After comparison, dial Exposure / Warmth / Film Grain / Halation / 6 Optical Light Leaks / Vignette / Quartz LED Date Stamps.
   - Export with 6 signature templates: **Full Bleed**, **Instant Card**, **35mm Sprocket Film**, **Cinema 2.39 Letterbox (with customizable bilingual movie subtitles)**, **Museum Gallery EXIF**, and **Y2K Digicam HUD**.
4. **4-Cut Photo Booth Studio (`人生四格`)**
   - Auto **3-second countdown 4-shot camera mode** OR pick 4 photos directly from your album.
   - 3 layouts (`1×4 Strip`, `2×2 Grid`, `3-Cut Cinema`) × 6 designer strip themes (`Seoul Cream`, `Midnight Noir`, `Kyoto Matcha`, `Blush Y2K`, `Retro Check`, `2027 Gold`) + stamps & custom footer title.
5. **35mm Backlit Contact Sheet & One-Tap Proof Poster**
   - Private local roll archive with sprocket-hole contact sheet lightbox, stock/favorites filters, full-screen darkroom loupe, and **One-Tap 35mm Contact Sheet Poster** export.

## Automated CI/CD (GitHub Actions → Apple Cloud Signing → TestFlight)

Push to `main` or run **Actions → Build & Deploy to TestFlight** to archive on `macos-26`, auto-register `com.cindy.LumiRoll`, cloud-sign via App Store Connect API, and upload straight to TestFlight.
