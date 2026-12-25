/// DUI Designer's custom Riot-style puzzle-piece launch splash overlay.
/// Renders a blueprint artboard + snap-grid + active crimson drafting slot + diagonal stylus
/// matching `assets/icons/dui-designer-glyph.svg`.
module dui_designer.designer_splash;

import dew.display_list : ColorRgba;
import dew.raster : fillCircleRaster, fillRoundedRectRaster, PixelSurface,
    RasterPath, strokeLineRaster, strokeRoundedRectRaster;
import dui.window.launch_splash : LaunchSplashConfig, SplashFinish, SplashShape;
import std.math : sin;

enum string designerVersion = {
    import std.string : strip;
    return import("VERSION").strip;
}();

private float max1(float v) @safe @nogc pure nothrow
{
    return v < 1.0f ? 1.0f : v;
}

/// Draw DUI Designer's blueprint artboard + stylus emblem inside the launch splash cavity.
void drawDuiDesignerSplashArtwork(ref PixelSurface surf, float cx, float cy, float size, float timeSec) @trusted nothrow
{
    const float s = size / 64.0f;
    const float ox = cx - 32.0f * s;
    const float oy = cy - 32.0f * s;
    const float pulse = 0.5f + 0.5f * sin(timeSec * 2.2f);

    // Subtle crimson drafting aura
    fillCircleRaster(surf, ox + 38.0f * s, oy + 38.0f * s, 21.0f * s, 200, 66, 58, cast(ubyte)(30 + 22 * pulse));

    // Rounded slate blueprint artboard
    fillRoundedRectRaster(surf, ox + 7.0f * s, oy + 7.0f * s, 50.0f * s, 50.0f * s, 9.0f * s, 38, 46, 62, 255);
    strokeRoundedRectRaster(surf, ox + 7.5f * s, oy + 7.5f * s, 49.0f * s, 49.0f * s, 8.5f * s, max1(1.1f * s), 130, 148, 178, 155);

    // Top ivory header bar inside artboard
    fillRoundedRectRaster(surf, ox + 13.0f * s, oy + 13.0f * s, 38.0f * s, 9.0f * s, 2.5f * s, 236, 240, 246, 255);
    // Left ivory sidebar panel
    fillRoundedRectRaster(surf, ox + 13.0f * s, oy + 26.0f * s, 11.0f * s, 25.0f * s, 2.5f * s, 204, 214, 228, 255);

    // Subtle snap grid lines in main canvas area
    strokeLineRaster(surf, ox + 36.0f * s, oy + 26.0f * s, ox + 36.0f * s, oy + 51.0f * s, max1(0.75f * s), 140, 158, 188, 90);
    strokeLineRaster(surf, ox + 28.0f * s, oy + 38.5f * s, ox + 51.0f * s, oy + 38.5f * s, max1(0.75f * s), 140, 158, 188, 90);

    // Active crimson drafting slot
    fillRoundedRectRaster(surf, ox + 28.0f * s, oy + 26.5f * s, 23.0f * s, 24.5f * s, 3.0f * s, 188, 58, 50, cast(ubyte)(210 + 35 * pulse));
    strokeRoundedRectRaster(surf, ox + 28.0f * s, oy + 26.5f * s, 23.0f * s, 24.5f * s, 3.0f * s, max1(1.0f * s), 255, 228, 224, 195);

    // Corner selection anchors around active drafting slot
    static immutable float[2][4] anchors = [
        [26.2f, 24.7f],
        [49.2f, 24.7f],
        [26.2f, 49.2f],
        [49.2f, 49.2f],
    ];
    foreach (a; anchors)
    {
        fillRoundedRectRaster(surf, ox + a[0] * s, oy + a[1] * s, 3.6f * s, 3.6f * s, 0.7f * s, 248, 249, 251, 255);
        strokeRoundedRectRaster(surf, ox + a[0] * s, oy + a[1] * s, 3.6f * s, 3.6f * s, 0.7f * s, max1(0.85f * s), 140, 40, 34, 255);
    }

    // Diagonal drafting stylus cutting into slot center
    RasterPath stylus;
    stylus.begin();
    stylus.moveTo(ox + 37.5f * s, oy + 40.5f * s);
    stylus.lineTo(ox + 52.5f * s, oy + 25.5f * s);
    stylus.lineTo(ox + 56.5f * s, oy + 29.5f * s);
    stylus.lineTo(ox + 41.5f * s, oy + 44.5f * s);
    stylus.lineTo(ox + 35.2f * s, oy + 46.8f * s);
    stylus.close();
    stylus.fill(surf, 248, 249, 251, 255);
    stylus.stroke(surf, max1(0.9f * s), 30, 36, 48, 220);

    // Crimson nib tip accent
    RasterPath nib;
    nib.begin();
    nib.moveTo(ox + 35.2f * s, oy + 46.8f * s);
    nib.lineTo(ox + 37.5f * s, oy + 40.5f * s);
    nib.lineTo(ox + 41.5f * s, oy + 44.5f * s);
    nib.close();
    nib.fill(surf, 210, 75, 66, 255);
}

/// Build DUI Designer's customized launch splash config on top of DUI's reusable engine.
LaunchSplashConfig makeDuiDesignerSplashConfig(bool dark = true) @safe nothrow
{
    import std.functional : toDelegate;
    LaunchSplashConfig cfg;
    cfg.appName = "DUI Designer";
    cfg.versionText = "v" ~ designerVersion;
    cfg.editionTag = "Visual UI Studio · Protobuf RPC";
    cfg.statusText = "Initializing studio…";
    cfg.shape = SplashShape.puzzleTile;
    cfg.finish = dark ? SplashFinish.brushedObsidian : SplashFinish.liquidTitanium;
    cfg.accent = ColorRgba.rgb(0xD2, 0x4B, 0x42);
    cfg.width = 360;
    cfg.height = 360;
    cfg.progress = -1.0f;
    cfg.animated = true;
    cfg.customArtwork = toDelegate(&drawDuiDesignerSplashArtwork);
    cfg.maxLifetimeMs = 10000;
    cfg.fadeOutMs = 240;
    return cfg;
}
